package main

import (
	"os"
	"syscall"
)

func systemProxy() string { return "" }

const game = "Nightfalcon.x86_64"
const helper = "Nightfalcon.Update"
const worker = "worker"

func alive(pid int) bool {
	e := syscall.Kill(pid, 0)
	return e == nil || e == syscall.EPERM
}

func free(root string) uint64 {
	var s syscall.Statfs_t
	if syscall.Statfs(root, &s) != nil {
		return 0
	}
	return s.Bavail * uint64(s.Bsize)
}

func lock(path string) (func(), error) {
	f, e := os.OpenFile(path, os.O_CREATE|os.O_RDWR|syscall.O_NOFOLLOW, 0600)
	if e != nil {
		return nil, e
	}
	if e = syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); e != nil {
		f.Close()
		return nil, e
	}
	return func() { f.Close() }, nil
}

func noteInstalled(_ string, _ string, _ Package) {}
