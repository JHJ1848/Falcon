package main

import (
	"archive/zip"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"
)

// Opt-in. A genuine previous ZIP supplies the base bytes. The legacy version
// has no updater: this test lends the new updater to a throwaway installation.
// No live installation path is accepted. No registry association is created.
func TestReleaseArchives(t *testing.T) {
	pack := os.Getenv("FALCON_QA_PACK")
	if pack == "" {
		t.Skip("No local release candidate")
	}
	oldPEM, oldBuild, oldVersion, oldBoot := publicPEM, installedBuild, installedVersion, boot
	defer func() { publicPEM, installedBuild, installedVersion, boot = oldPEM, oldBuild, oldVersion, oldBoot }()
	publicPEM = os.Getenv("FALCON_QA_PEM")
	installedBuild = os.Getenv("FALCON_QA_BUILD")
	installedVersion = os.Getenv("FALCON_QA_VERSION")
	raw := readSmall(filepath.Join(pack, feed), 512*1024)
	rel, p, err := verifyFeed(raw, "delta")
	if err != nil {
		t.Fatal(err)
	}
	previous, err := zip.OpenReader(os.Getenv("FALCON_QA_BASE"))
	if err != nil {
		t.Fatal(err)
	}
	defer previous.Close()
	root := t.TempDir()
	dir := filepath.Join(root, cache)
	sub := func(name string) string {
		v := filepath.Join(dir, name)
		if err := os.MkdirAll(v, 0700); err != nil {
			t.Fatal(err)
		}
		return v
	}
	for _, key := range []string{"HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"} {
		t.Setenv(key, sub(key))
	}
	for _, item := range previous.File {
		name := filepath.Base(item.Name)
		if name != game && name != "Nightfalcon.pck" {
			continue
		}
		dest := filepath.Join(root, name)
		in, err := item.Open()
		if err != nil {
			t.Fatal(err)
		}
		out, err := os.OpenFile(dest, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0700)
		if err != nil {
			t.Fatal(err)
		}
		n, err := io.Copy(out, io.LimitReader(in, p.Delta.Base[name].Size+1))
		out.Close()
		in.Close()
		if err != nil || n != p.Delta.Base[name].Size || !matches(dest, p.Delta.Base[name]) {
			t.Fatalf("wrong base %s", name)
		}
	}
	for _, kind := range []string{"full", "delta"} {
		a := p.Full
		if kind == "delta" {
			a = p.Delta
		}
		stage := sub("stage-" + kind)
		err = unpack(root, stage, filepath.Join(pack, filepath.Base(a.Name)), p, kind, func(int) {})
		if err != nil {
			t.Fatalf("%s stage: %v", kind, err)
		}
		for name, file := range p.Files {
			if !matches(filepath.Join(stage, name), file) {
				t.Fatalf("%s digest %s", kind, name)
			}
		}
		t.Logf("%s reconstructed %d files from %d bytes", kind, len(p.Files), a.Size)
	}
	tx := transaction{root: root, dir: dir, stage: sub("stage-delta"), backup: sub("backup"), token: "ad628c6bd107f022bfa906c16ce57818"}
	var child *exec.Cmd
	boot = func(folder, flag string) (*exec.Cmd, error) {
		var err error
		child, err = run(folder, game, "--headless", "--audio-driver", "Dummy", "--log-file", filepath.Join(dir, "game.log"), "--", flag)
		return child, err
	}
	defer func() {
		if child != nil && child.Process != nil {
			child.Process.Kill()
			time.Sleep(400 * time.Millisecond)
		}
	}()
	if err = tx.swap(rel, p); err != nil {
		t.Fatalf("commit: %v\n%.1200s", err, readSmall(filepath.Join(dir, "game.log"), 1<<20))
	}
	for name, file := range p.Files {
		if !matches(filepath.Join(root, name), file) {
			t.Fatalf("live digest %s", name)
		}
	}
	t.Logf("game confirmed version %s build %d from packaged main menu", rel.Version, rel.Build)
}
