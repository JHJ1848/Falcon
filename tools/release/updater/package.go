// Nightfalcon's portable, per-user installer. No network, shell, or admin rights.
package main

import (
	"archive/zip"
	"bytes"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
)

var publicPEM, installedBuild, installedVersion string

type File struct {
	Size   int64
	SHA256 string
}
type Asset struct {
	File
	Name   string
	Source int
	Base   map[string]File
}
type Package struct {
	Full, Delta Asset
	Files       map[string]File
}
type Release struct {
	Schema, Build         int
	App, Version, Channel string
	Packages              map[string]Package
}

func version(v string) int64 {
	x := strings.Split(v, ".")
	if len(x) != 3 {
		return -1
	}
	var n int64
	for _, s := range x {
		a, e := strconv.Atoi(s)
		if e != nil || a < 0 || a > 99999 || strconv.Itoa(a) != s {
			return -1
		}
		n = n*100000 + int64(a)
	}
	return n
}

func verifyFeed(raw []byte, kind string) (Release, Package, error) {
	var rel Release
	var empty Package
	invalid := errors.New("signature")
	var signed struct{ Payload, Signature []byte }
	if len(raw) > 512*1024 || json.Unmarshal(raw, &signed) != nil {
		return rel, empty, invalid
	}
	material, e := base64.StdEncoding.DecodeString(publicPEM)
	if e != nil {
		return rel, empty, invalid
	}
	block, _ := pem.Decode(material)
	if block == nil {
		return rel, empty, invalid
	}
	key, e := x509.ParsePKIXPublicKey(block.Bytes)
	if e != nil {
		return rel, empty, invalid
	}
	pub, ok := key.(*rsa.PublicKey)
	h := sha256.Sum256(signed.Payload)
	if !ok || pub.N.BitLen() < 3072 || rsa.VerifyPKCS1v15(pub, crypto.SHA256, h[:], signed.Signature) != nil {
		return rel, empty, invalid
	}
	if json.Unmarshal(signed.Payload, &rel) != nil || rel.Schema != 1 || rel.App != "io.github.jhj1848.falcon" || rel.Channel != "stable" {
		return rel, empty, invalid
	}
	build, e := strconv.Atoi(installedBuild)
	next, prev := version(rel.Version), version(installedVersion)
	if e != nil || prev < 0 || next < 0 || build <= 0 || rel.Build <= 0 {
		return rel, empty, errors.New("version")
	}
	if kind == "repair" {
		if rel.Build != build || next != prev {
			return rel, empty, errors.New("version")
		}
	} else if rel.Build <= build || next <= prev {
		return rel, empty, errors.New("version")
	}
	p, ok := rel.Packages[runtime.GOOS+"-x86_64"]
	if !ok || runtime.GOARCH != "amd64" {
		return rel, empty, errors.New("platform")
	}
	for _, name := range []string{game, helper, "Nightfalcon.pck"} {
		if !valid(p.Files[name]) {
			return rel, empty, errors.New("manifest")
		}
	}
	for name, f := range p.Files {
		if !allowed(name) || !valid(f) {
			return rel, empty, errors.New("manifest")
		}
	}
	if kind == "delta" && (p.Delta.Source != build || !valid(p.Delta.File) || !valid(p.Delta.Base[game]) || !valid(p.Delta.Base["Nightfalcon.pck"])) {
		return rel, empty, errors.New("base")
	}
	if !valid(p.Full.File) {
		return rel, empty, errors.New("manifest")
	}
	return rel, p, nil
}

func valid(f File) bool {
	_, e := hex.DecodeString(f.SHA256)
	return e == nil && len(f.SHA256) == 64 && f.Size > 0 && f.Size <= 4<<30
}

func allowed(name string) bool {
	switch name {
	case game, helper, "Nightfalcon.pck", "RELEASE.md", "试玩说明.txt", "夜隼素材来源.md", "装配与远航.md",
		"GODOT_LICENSES.txt", "OFL-NotoSansSC.txt", "Go-LICENSE.txt", "audio.json", "launch.png", "developer.png":
		return true
	}
	return false
}

func sum(in *os.File, f File) bool {
	st, e := in.Stat()
	if e != nil || !st.Mode().IsRegular() || st.Size() != f.Size {
		return false
	}
	h := sha256.New()
	_, e = io.Copy(h, io.NewSectionReader(in, 0, f.Size))
	return e == nil && hex.EncodeToString(h.Sum(nil)) == f.SHA256
}

func regular(path string) bool {
	info, e := os.Lstat(path)
	return e == nil && info.Mode().IsRegular()
}

func matches(path string, f File) bool {
	if !regular(path) {
		return false
	}
	in, e := os.Open(path)
	if e != nil {
		return false
	}
	defer in.Close()
	return sum(in, f)
}

// Delta records are either literals or bounded slices of a validated old file.
// The decompressed length and the final digest both come from the signed feed.
func expand(src io.Reader, dst io.Writer, base *os.File, old, size int64) error {
	bad := errors.New("delta")
	magic := make([]byte, 8)
	if _, e := io.ReadFull(src, magic); e != nil || !bytes.Equal(magic, []byte("NFDELTA1")) {
		return bad
	}
	var buf [13]byte
	for count := 0; size > 0; count++ {
		if count > 1000000 {
			return bad
		}
		if _, e := io.ReadFull(src, buf[:5]); e != nil {
			return bad
		}
		n := int64(binary.LittleEndian.Uint32(buf[1:5]))
		if n <= 0 || n > size {
			return bad
		}
		from := src
		switch buf[0] {
		case 0:
		case 1:
			if _, e := io.ReadFull(src, buf[5:]); e != nil {
				return bad
			}
			offset := int64(binary.LittleEndian.Uint64(buf[5:]))
			if offset < 0 || offset > old-n {
				return bad
			}
			from = io.NewSectionReader(base, offset, n)
		default:
			return bad
		}
		if _, e := io.CopyN(dst, from, n); e != nil {
			return bad
		}
		size -= n
	}
	return eof(src)
}

func eof(reader io.Reader) error {
	var b [1]byte
	if n, e := reader.Read(b[:]); n != 0 || e != io.EOF {
		return errors.New("archive")
	}
	return nil
}

func extract(entry *zip.File, src, dest string, f, old File, delta bool) error {
	if !entry.Mode().IsRegular() {
		return errors.New("archive")
	}
	in, e := entry.Open()
	if e != nil {
		return errors.New("archive")
	}
	defer in.Close()
	mode := os.FileMode(0644)
	if filepath.Base(dest) == game || filepath.Base(dest) == helper {
		mode = 0755
	}
	out, e := os.OpenFile(dest, os.O_WRONLY|os.O_CREATE|os.O_EXCL, mode)
	if e != nil {
		return errors.New("write")
	}
	defer out.Close()
	h := sha256.New()
	w := io.MultiWriter(h, out)
	if delta {
		if !regular(src) {
			return errors.New("base")
		}
		from, e := os.Open(src)
		if e != nil {
			return errors.New("base")
		}
		defer from.Close()
		if !sum(from, old) {
			return errors.New("base")
		}
		if e := expand(in, w, from, old.Size, f.Size); e != nil {
			return e
		}
	} else {
		if entry.UncompressedSize64 != uint64(f.Size) {
			return errors.New("archive")
		}
		if _, e = io.CopyN(w, in, f.Size); e != nil || eof(in) != nil {
			return errors.New("archive")
		}
	}
	if hex.EncodeToString(h.Sum(nil)) != f.SHA256 {
		return errors.New("digest")
	}
	if out.Sync() != nil || out.Close() != nil {
		return errors.New("write")
	}
	return nil
}

func unpack(root, stage, path string, p Package, kind string, progress func(int)) error {
	a := p.Full
	if kind == "delta" {
		a = p.Delta
	}
	if !regular(path) {
		return errors.New("digest")
	}
	raw, e := os.Open(path)
	if e != nil {
		return errors.New("read")
	}
	defer raw.Close()
	if !sum(raw, a.File) {
		return errors.New("digest")
	}
	z, e := zip.NewReader(raw, a.Size)
	if e != nil || len(z.File) != len(p.Files) {
		return errors.New("archive")
	}
	var total, done int64
	for _, f := range p.Files {
		total += f.Size
	}
	seen := map[string]bool{}
	for _, entry := range z.File {
		name := strings.TrimPrefix(entry.Name, "Nightfalcon/")
		delta := strings.HasSuffix(name, ".delta")
		name = strings.TrimSuffix(name, ".delta")
		f, ok := p.Files[name]
		wantDelta := kind == "delta" && (name == game || name == "Nightfalcon.pck")
		if !ok || seen[name] || !allowed(name) || !strings.HasPrefix(entry.Name, "Nightfalcon/") || delta != wantDelta {
			return errors.New("archive")
		}
		seen[name] = true
		if e = extract(entry, filepath.Join(root, name), filepath.Join(stage, name), f, p.Delta.Base[name], delta); e != nil {
			return e
		}
		done += f.Size
		progress(int(done * 100 / total))
	}
	return nil
}

func packagePath(dir string, a Asset) string {
	return filepath.Join(dir, fmt.Sprintf("%s.pkg", a.SHA256))
}
