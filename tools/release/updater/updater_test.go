package main

import (
	"bytes"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func meta(data []byte) File {
	h := sha256.Sum256(data)
	return File{Size: int64(len(data)), SHA256: hex.EncodeToString(h[:])}
}

func write(t *testing.T, path string, body []byte) {
	t.Helper()
	if e := os.WriteFile(path, body, 0644); e != nil {
		t.Fatal(e)
	}
}

func TestDeltaBounds(t *testing.T) {
	base := filepath.Join(t.TempDir(), "base")
	write(t, base, []byte("0123456789"))
	f, e := os.Open(base)
	if e != nil {
		t.Fatal(e)
	}
	defer f.Close()
	var w bytes.Buffer
	w.WriteString("NFDELTA1")
	w.WriteByte(1)
	binary.Write(&w, binary.LittleEndian, uint32(3))
	binary.Write(&w, binary.LittleEndian, uint64(2))
	w.WriteByte(0)
	binary.Write(&w, binary.LittleEndian, uint32(2))
	w.WriteString("ab")
	for _, line := range []struct {
		data      string
		size, old int64
		ok        bool
	}{
		{w.String(), 5, 10, true}, {w.String() + "X", 5, 10, false}, {w.String(), 5, 4, false},
		{w.String(), 4, 10, false}, {w.String(), 6, 10, false}, {"NOTDELTA", 5, 10, false},
	} {
		var got bytes.Buffer
		err := expand(strings.NewReader(line.data), &got, f, line.old, line.size)
		if line.ok != (err == nil) || line.ok && got.String() != "234ab" {
			t.Fatal(line, got.String(), err)
		}
	}
}

func TestSignedPolicy(t *testing.T) {
	oldPub, oldVersion, oldBuild := publicPEM, installedVersion, installedBuild
	defer func() { publicPEM, installedVersion, installedBuild = oldPub, oldVersion, oldBuild }()
	key, e := rsa.GenerateKey(rand.Reader, 3072)
	if e != nil {
		t.Fatal(e)
	}
	pub, _ := x509.MarshalPKIXPublicKey(&key.PublicKey)
	publicPEM = base64.StdEncoding.EncodeToString(pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: pub}))
	installedBuild = "1002"
	installedVersion = "0.0.99"
	d := meta([]byte("test"))
	p := Package{Full: Asset{File: d}, Files: map[string]File{game: d, helper: d, "Nightfalcon.pck": d}}
	rel := Release{1, 1003, "io.github.jhj1848.falcon", "0.1.0", "stable", map[string]Package{"windows-x86_64": p, "linux-x86_64": p}}
	signed := func() []byte {
		data, _ := json.Marshal(rel)
		h := sha256.Sum256(data)
		sig, e := rsa.SignPKCS1v15(rand.Reader, key, crypto.SHA256, h[:])
		if e != nil {
			t.Fatal(e)
		}
		b, _ := json.Marshal(map[string][]byte{"payload": data, "signature": sig})
		return b
	}
	check := func(raw []byte, kind string, want bool) {
		t.Helper()
		if _, _, e := verifyFeed(raw, kind); (e == nil) != want {
			t.Fatal("bad trust decision", kind, e)
		}
	}
	raw := signed()
	check(raw, "full", true)
	check(raw, "delta", false)
	check(raw, "repair", false)
	raw[19] ^= 1
	check(raw, "full", false)
	installedBuild = "1003"
	installedVersion = "0.1.0"
	check(signed(), "full", false)
	check(signed(), "repair", true)
	installedBuild = "1001"
	installedVersion = "0.3.0"
	check(signed(), "full", false)
	installedVersion = "0.0.99"
	for _, bad := range []string{"../outside", "hangar_v1.cfg", "dir/name", "Nightfalcon.exe:alternate", "..\\secret", "c:/Users"} {
		p.Files[bad] = d
		check(signed(), "full", false)
		delete(p.Files, bad)
	}
	rel.Channel = "lab"
	check(signed(), "full", false)
}

func scenario(t *testing.T) transaction {
	root := t.TempDir()
	dir := filepath.Join(root, cache)
	tx := transaction{root, dir, filepath.Join(dir, "stage"), filepath.Join(dir, "backup"), "00112233445566778899aabbccddeeff", "full", 0}
	for _, path := range []string{dir, tx.stage, tx.backup} {
		if e := os.Mkdir(path, 0700); e != nil {
			t.Fatal(e)
		}
	}
	return tx
}

// Test-only child. This is a go test binary, never an entry point in shipped code.
func TestAckChild(t *testing.T) {
	if os.Getenv("NF_ACK_TEST_CHILD") != "1" {
		return
	}
	args := os.Args
	name, value := args[len(args)-2], args[len(args)-1]
	if value != "timeout" {
		write(t, name, []byte(value))
	}
	time.Sleep(time.Second)
}

func TestCommitAndRollback(t *testing.T) {
	saved, timeout := boot, ackTimeout
	defer func() { boot, ackTimeout = saved, timeout }()
	for _, mode := range []string{"ok", "wrong", "timeout", "missing", "corrupt"} {
		t.Run(mode, func(t *testing.T) {
			tx := scenario(t)
			old, newdata := []byte("original"), []byte("replacement")
			p := Package{Files: map[string]File{game: meta(newdata), "Nightfalcon.pck": meta(newdata), helper: meta(newdata)}}
			for n := range p.Files {
				if n != helper {
					write(t, filepath.Join(tx.root, n), old)
				}
				write(t, filepath.Join(tx.stage, n), newdata)
			}
			save := filepath.Join(tx.root, "hangar_v1.cfg")
			write(t, save, old)
			if mode == "corrupt" {
				write(t, filepath.Join(tx.stage, "Nightfalcon.pck"), old)
			}
			ackTimeout = 500 * time.Millisecond
			var proc *exec.Cmd
			boot = func(root, flag string) (*exec.Cmd, error) {
				if mode == "missing" {
					return nil, os.ErrNotExist
				}
				value := mode
				if mode == "ok" {
					value = tx.token + "/0.1.0/1003"
				}
				proc = exec.Command(os.Args[0], "-test.run=^TestAckChild$", "--", filepath.Join(tx.dir, "boot-"+tx.token), value)
				proc.Env = append(os.Environ(), "NF_ACK_TEST_CHILD=1")
				return proc, proc.Start()
			}
			e := tx.swap(Release{Version: "0.1.0", Build: 1003}, p)
			if (e == nil) != (mode == "ok") {
				t.Fatal(mode, e)
			}
			if mode == "ok" {
				proc.Process.Kill()
			}
			for n := range p.Files {
				path := filepath.Join(tx.root, n)
				if mode == "ok" {
					if !matches(path, meta(newdata)) {
						t.Fatal("new file missing")
					}
				} else if n == helper {
					if regular(path) {
						t.Fatal("left new helper")
					}
				} else if !matches(path, meta(old)) {
					t.Fatal("could not restore", n)
				}
			}
			if !matches(save, meta(old)) || regular(filepath.Join(tx.dir, "pending.json")) {
				t.Fatal("profile/journal")
			}
		})
	}
}
