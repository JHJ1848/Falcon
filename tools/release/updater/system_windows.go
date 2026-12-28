package main

import (
	"path/filepath"
	"strings"
	"syscall"
	"unsafe"
)

// Read only the user's explicit HTTPS proxy. Do not run PAC files or
// print credentials, unrelated keys or bypass rules.
func systemProxy() string {
	const path = "Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings"
	var k syscall.Handle
	if syscall.RegOpenKeyEx(syscall.HKEY_CURRENT_USER, ptr(path), 0, syscall.KEY_QUERY_VALUE, &k) != nil {
		return ""
	}
	defer syscall.RegCloseKey(k)
	var flag, kind uint32
	n := uint32(4)
	if syscall.RegQueryValueEx(k, ptr("ProxyEnable"), nil, &kind, (*byte)(unsafe.Pointer(&flag)), &n) != nil || kind != syscall.REG_DWORD || flag == 0 {
		return ""
	}
	var buf [4096]uint16
	n = uint32(len(buf) * 2)
	if syscall.RegQueryValueEx(k, ptr("ProxyServer"), nil, &kind, (*byte)(unsafe.Pointer(&buf[0])), &n) != nil || kind != syscall.REG_SZ {
		return ""
	}
	for _, part := range strings.Split(syscall.UTF16ToString(buf[:]), ";") {
		if strings.Contains(part, "=") && !strings.HasPrefix(strings.ToLower(part), "https=") {
			continue
		}
		part = strings.TrimPrefix(strings.TrimPrefix(strings.ToLower(part), "https="), "http://")
		if !strings.ContainsAny(part, "@/\\\n\r ") && strings.Count(part, ":") == 1 {
			return part
		}
	}
	return ""
}

const game = "Nightfalcon.exe"
const helper = "Nightfalcon.Update.exe"
const worker = "worker.exe"

func alive(pid int) bool {
	h, e := syscall.OpenProcess(syscall.SYNCHRONIZE, false, uint32(pid))
	if e != nil {
		return e == syscall.ERROR_ACCESS_DENIED
	}
	defer syscall.CloseHandle(h)
	r, _ := syscall.WaitForSingleObject(h, 0)
	return r != syscall.WAIT_OBJECT_0
}
func free(root string) uint64 {
	p, _ := syscall.UTF16PtrFromString(root)
	var available uint64
	call := syscall.NewLazyDLL("kernel32.dll").NewProc("GetDiskFreeSpaceExW")
	call.Call(uintptr(unsafe.Pointer(p)), uintptr(unsafe.Pointer(&available)), 0, 0)
	return available
}
func lock(path string) (func(), error) {
	p, _ := syscall.UTF16PtrFromString(path)
	h, e := syscall.CreateFile(p, syscall.GENERIC_WRITE, 0, nil, syscall.OPEN_ALWAYS,
		syscall.FILE_ATTRIBUTE_NORMAL|syscall.FILE_FLAG_OPEN_REPARSE_POINT, 0)
	if e != nil {
		return nil, e
	}
	return func() { syscall.CloseHandle(h) }, nil
}
func ptr(s string) *uint16 { p, _ := syscall.UTF16PtrFromString(s); return p }

// Preserve shortcuts and the uninstall record. A portable copy must never
// change the version of a separate Inno installation.
func noteInstalled(root, v string, p Package) {
	const path = "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\io.github.jhj1848.falcon_is1"
	var k syscall.Handle
	if syscall.RegOpenKeyEx(syscall.HKEY_CURRENT_USER, ptr(path), 0, syscall.KEY_QUERY_VALUE|syscall.KEY_SET_VALUE, &k) != nil {
		return
	}
	defer syscall.RegCloseKey(k)
	var buf [32768]uint16
	n := uint32(len(buf) * 2)
	var kind uint32
	if syscall.RegQueryValueEx(k, ptr("InstallLocation"), nil, &kind, (*byte)(unsafe.Pointer(&buf[0])), &n) != nil ||
		kind != syscall.REG_SZ || !strings.EqualFold(filepath.Clean(syscall.UTF16ToString(buf[:])), filepath.Clean(root)) {
		return
	}
	call := syscall.NewLazyDLL("advapi32.dll").NewProc("RegSetValueExW")
	write := func(name, value string) {
		w, _ := syscall.UTF16FromString(value)
		call.Call(uintptr(k), uintptr(unsafe.Pointer(ptr(name))), 0, syscall.REG_SZ, uintptr(unsafe.Pointer(&w[0])), uintptr(len(w)*2))
	}
	write("DisplayVersion", v)
	write("DisplayName", "夜隼 · Falcon "+v)
	var bytes int64
	for _, f := range p.Files {
		bytes += f.Size
	}
	size := uint32((bytes + 1023) / 1024)
	call.Call(uintptr(k), uintptr(unsafe.Pointer(ptr("EstimatedSize"))), 0, syscall.REG_DWORD, uintptr(unsafe.Pointer(&size)), 4)
}
