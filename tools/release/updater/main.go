package main

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strconv"
	"time"
)

const cache = ".falcon-update"
const feed = "nightfalcon-stable.json"

var ackTimeout = 100 * time.Second

type transaction struct {
	root, dir, stage, backup, token, kind string
	parent                                int
}

func directory(path string) bool {
	st, e := os.Lstat(path)
	return e == nil && st.IsDir() && st.Mode()&os.ModeSymlink == 0
}
func readSmall(path string, limit int64) []byte {
	if !regular(path) {
		return nil
	}
	f, e := os.Open(path)
	if e != nil {
		return nil
	}
	defer f.Close()
	b, e := io.ReadAll(io.LimitReader(f, limit+1))
	if e != nil || int64(len(b)) > limit {
		return nil
	}
	return b
}
func (tx *transaction) report(phase, code string, percent int) bool {
	data, _ := json.Marshal(map[string]any{"token": tx.token, "phase": phase, "code": code, "percent": percent})
	name := filepath.Join(tx.dir, "status.json")
	f, e := os.CreateTemp(tx.dir, ".status-")
	if e != nil {
		return false
	}
	defer os.Remove(f.Name())
	_, e = f.Write(data)
	if f.Close() != nil || e != nil {
		return false
	}
	return os.Rename(f.Name(), name) == nil
}
func (tx *transaction) authorized() bool {
	until := time.Now().Add(60 * time.Second)
	for time.Now().Before(until) {
		if string(readSmall(filepath.Join(tx.dir, "apply-"+tx.token), 48)) == tx.token {
			return true
		}
		if !alive(tx.parent) {
			return false
		}
		time.Sleep(120 * time.Millisecond)
	}
	return false
}
func waitForExit(pid int) bool {
	until := time.Now().Add(35 * time.Second)
	for time.Now().Before(until) {
		if !alive(pid) {
			return true
		}
		time.Sleep(160 * time.Millisecond)
	}
	return false
}
func run(dir, name string, args ...string) (*exec.Cmd, error) {
	cmd := exec.Command(filepath.Join(dir, name), args...)
	cmd.Dir = dir
	if e := cmd.Start(); e != nil {
		return nil, e
	}
	return cmd, nil
}

var boot = func(root, flag string) (*exec.Cmd, error) { return run(root, game, "--", flag) }

func (tx *transaction) confirm(rel Release) bool {
	name := filepath.Join(tx.dir, "boot-"+tx.token)
	if _, e := os.Lstat(name); !os.IsNotExist(e) {
		return false
	}
	c, e := boot(tx.root, "--nf-activate="+tx.token)
	if e != nil {
		return false
	}
	stopped := make(chan struct{})
	go func() { c.Wait(); close(stopped) }()
	expected := fmt.Sprintf("%s/%s/%d", tx.token, rel.Version, rel.Build)
	tick := time.NewTicker(175 * time.Millisecond)
	defer tick.Stop()
	until := time.After(ackTimeout)
	for {
		select {
		case <-stopped:
			return false
		case <-until:
			c.Process.Kill()
			<-stopped
			return false
		case <-tick.C:
			if string(readSmall(name, 128)) == expected {
				return true
			}
		}
	}
}

func copyFile(src, dst string, mode os.FileMode) error {
	f, e := os.Open(src)
	if e != nil {
		return e
	}
	defer f.Close()
	out, e := os.OpenFile(dst, os.O_WRONLY|os.O_CREATE|os.O_EXCL, mode)
	if e != nil {
		return e
	}
	_, e = io.Copy(out, f)
	if e == nil {
		e = out.Sync()
	}
	if closeErr := out.Close(); e == nil {
		e = closeErr
	}
	if e != nil {
		os.Remove(dst)
	}
	return e
}

// Install files in deterministic order with the game executable last.
// Never operate on a path taken from a download or the command line.
func order(files map[string]File) []string {
	names := []string{}
	for n := range files {
		if n != game {
			names = append(names, n)
		}
	}
	sort.Strings(names)
	return append(names, game)
}

func (tx *transaction) swap(rel Release, p Package) error {
	names := order(p.Files)
	was := map[string]bool{}
	for _, name := range names {
		if !allowed(name) || !matches(filepath.Join(tx.stage, name), p.Files[name]) {
			return errors.New("digest")
		}
		live := filepath.Join(tx.root, name)
		st, e := os.Lstat(live)
		if os.IsNotExist(e) && name != game && name != "Nightfalcon.pck" {
			continue
		}
		if e != nil || !st.Mode().IsRegular() {
			return errors.New("write")
		}
		bak := filepath.Join(tx.backup, name)
		if os.Link(live, bak) != nil && copyFile(live, bak, st.Mode().Perm()) != nil {
			return errors.New("backup")
		}
		was[name] = true
	}
	journal := filepath.Join(tx.dir, "pending.json")
	data, _ := json.Marshal(map[string]any{"token": tx.token, "build": rel.Build, "version": rel.Version, "files": names, "present": was})
	j, e := os.OpenFile(journal, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if e != nil {
		return errors.New("pending")
	}
	_, e = j.Write(data)
	if e != nil || j.Sync() != nil || j.Close() != nil {
		j.Close()
		os.Remove(journal)
		return errors.New("write")
	}

	changed := 0
	reason := "boot"
	for _, name := range names {
		if os.Rename(filepath.Join(tx.stage, name), filepath.Join(tx.root, name)) != nil {
			reason = "replace"
			break
		}
		changed++
	}
	if changed == len(names) && tx.confirm(rel) {
		noteInstalled(tx.root, rel.Version, p)
		os.Remove(journal)
		return nil
	}
	for i := changed - 1; i >= 0; i-- {
		name := names[i]
		path := filepath.Join(tx.root, name)
		if was[name] {
			if os.Rename(filepath.Join(tx.backup, name), path) != nil {
				return errors.New("recover")
			}
		} else if os.Remove(path) != nil {
			return errors.New("recover")
		}
	}
	os.Remove(journal)
	return errors.New(reason)
}

func (tx *transaction) apply() error {
	unlock, e := lock(filepath.Join(tx.dir, "lock"))
	if e != nil {
		return errors.New("busy")
	}
	defer unlock()
	if _, e = os.Lstat(filepath.Join(tx.dir, "pending.json")); !os.IsNotExist(e) {
		return errors.New("pending")
	}
	tx.report("staging", "", 0)
	rel, p, e := verifyFeed(readSmall(filepath.Join(tx.dir, feed), 512*1024), tx.kind)
	if e != nil {
		return e
	}
	asset := p.Full
	if tx.kind == "delta" {
		asset = p.Delta
	}
	var budget uint64 = 96 << 20
	for _, f := range p.Files {
		budget += 2 * uint64(f.Size)
	}
	if free(tx.root) < budget {
		return errors.New("space")
	}
	path := packagePath(tx.dir, asset)
	if os.Mkdir(tx.stage, 0700) != nil {
		return errors.New("write")
	}
	// These are brand new private directories. Clean only names in
	// the authenticated, whitelisted release. Keep recovery copies if needed.
	keep := false
	defer func() {
		for name := range p.Files {
			os.Remove(filepath.Join(tx.stage, name))
			if !keep {
				os.Remove(filepath.Join(tx.backup, name))
			}
		}
		os.Remove(tx.stage)
		if !keep {
			os.Remove(tx.backup)
		}
		os.Remove(filepath.Join(tx.dir, "apply-"+tx.token))
		os.Remove(filepath.Join(tx.dir, "boot-"+tx.token))
	}()
	if os.Mkdir(tx.backup, 0700) != nil {
		return errors.New("write")
	}
	e = unpack(tx.root, tx.stage, path, p, tx.kind, func(n int) { tx.report("staging", "", n) })
	if e != nil {
		return e
	}
	if !tx.report("ready", "", 100) || !tx.authorized() {
		return errors.New("cancelled")
	}
	if !waitForExit(tx.parent) {
		return errors.New("busy")
	}
	tx.report("installing", "", 100)
	e = tx.swap(rel, p)
	if e != nil {
		keep = e.Error() == "recover"
		if !keep {
			tx.report("rolledback", e.Error(), 0)
			if cmd, err := boot(tx.root, "--nf-reverted="+tx.token); err == nil {
				cmd.Process.Release()
			}
			return nil
		}
		return e
	}
	tx.report("confirmed", rel.Version, 100)
	os.Remove(path)
	return nil
}

func main() {
	if len(os.Args) == 2 && os.Args[1] == "--system-proxy" {
		fmt.Print(systemProxy())
		return
	}
	if len(os.Args) != 5 {
		return
	}
	action, token, kind := os.Args[1], os.Args[2], os.Args[3]
	b, e := hex.DecodeString(token)
	if e != nil || len(b) != 16 || (kind != "delta" && kind != "full" && kind != "repair") {
		return
	}
	parent, e := strconv.Atoi(os.Args[4])
	if e != nil || parent <= 1 || !alive(parent) {
		return
	}
	self, e := os.Executable()
	if e != nil {
		return
	}
	dir := filepath.Dir(self)
	if action == "--prepare" && filepath.Base(self) == helper {
		work := filepath.Join(dir, cache)
		if !directory(work) {
			return
		}
		tx := transaction{dir: work, token: token}
		// Run from the private staging folder so the installed updater
		// can itself be replaced, even on Windows.
		unlock, e := lock(filepath.Join(work, "lock"))
		if e != nil {
			return
		}
		if !tx.report("staging", "", 0) {
			unlock()
			return
		}
		temp := filepath.Join(work, worker)
		if regular(temp) {
			os.Remove(temp)
		}
		e = copyFile(self, temp, 0755)
		unlock()
		if e != nil {
			tx.report("failed", "write", 0)
			return
		}
		cmd, e := run(work, worker, "--apply", token, kind, os.Args[4])
		if e != nil {
			tx.report("failed", "launch", 0)
			return
		}
		cmd.Process.Release()
		return
	}
	if action != "--apply" || filepath.Base(dir) != cache || filepath.Base(self) != worker || !directory(dir) {
		return
	}
	root := filepath.Dir(dir)
	src, e := os.ReadFile(self)
	if e != nil {
		return
	}
	h := sha256.Sum256(src)
	if !matches(filepath.Join(root, helper), File{int64(len(src)), hex.EncodeToString(h[:])}) {
		return
	}
	tx := transaction{root, dir, filepath.Join(dir, "stage-"+token), filepath.Join(dir, "backup-"+token), token, kind, parent}
	if e = tx.apply(); e != nil {
		tx.report("failed", e.Error(), 0)
	}
}
