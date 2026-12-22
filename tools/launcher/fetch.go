package main

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"mime"
	"net/http"
	"net/url"
	"os/exec"
	"path"
	"path/filepath"
	"runtime"
	"strings"
	"time"
)

// maxFetchBytes caps a single download so a stray link cannot fill the disk.
const maxFetchBytes = 60 << 20 // 60 MB

type fetchResult struct {
	OK       bool   `json:"ok"`
	Error    string `json:"error,omitempty"`
	Filename string `json:"filename,omitempty"`
	MimeType string `json:"mimeType,omitempty"`
	Size     int    `json:"size"`
	Data     string `json:"data,omitempty"` // base64
}

// directURL turns a sharing link into the link that serves the file itself.
func directURL(raw string) string {
	u, err := url.Parse(raw)
	if err != nil {
		return raw
	}
	host := strings.ToLower(u.Host)
	// Google Drive: /file/d/<id>/view -> /uc?export=download&id=<id>
	if strings.Contains(host, "drive.google.com") || strings.Contains(host, "docs.google.com") {
		parts := strings.Split(strings.Trim(u.Path, "/"), "/")
		for i, p := range parts {
			if p == "d" && i+1 < len(parts) {
				return "https://drive.google.com/uc?export=download&id=" + parts[i+1]
			}
		}
		if id := u.Query().Get("id"); id != "" {
			return "https://drive.google.com/uc?export=download&id=" + id
		}
	}
	// Dropbox: force raw download.
	if strings.Contains(host, "dropbox.com") {
		q := u.Query()
		q.Set("dl", "1")
		u.RawQuery = q.Encode()
		return u.String()
	}
	return raw
}

func nameFromURL(u string) string {
	p, err := url.Parse(u)
	if err != nil {
		return ""
	}
	base := path.Base(p.Path)
	if base == "." || base == "/" || base == "" {
		return ""
	}
	return base
}

func fetchFile(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, fetchResult{Error: "POST only"})
		return
	}
	var body struct {
		URL string `json:"url"`
	}
	if err := json.NewDecoder(io.LimitReader(r.Body, 1<<16)).Decode(&body); err != nil {
		writeJSON(w, fetchResult{Error: "bad request"})
		return
	}
	target := strings.TrimSpace(body.URL)
	if target == "" {
		writeJSON(w, fetchResult{Error: "empty link"})
		return
	}
	if !strings.HasPrefix(target, "http://") && !strings.HasPrefix(target, "https://") {
		target = "https://" + target
	}
	res := download(directURL(target))
	writeJSON(w, res)
}

func download(target string) fetchResult {
	client := &http.Client{Timeout: 90 * time.Second}
	req, err := http.NewRequest(http.MethodGet, target, nil)
	if err != nil {
		return fetchResult{Error: "that is not a valid link"}
	}
	req.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) MedQ/1.0")
	resp, err := client.Do(req)
	if err != nil {
		return fetchResult{Error: "could not reach the link: " + err.Error()}
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 400 {
		return fetchResult{Error: fmt.Sprintf("the link answered %d", resp.StatusCode)}
	}

	ctype := resp.Header.Get("Content-Type")
	disp := resp.Header.Get("Content-Disposition")
	name := filenameFromDisposition(disp)
	if name == "" {
		name = nameFromURL(resp.Request.URL.String())
	}
	if name == "" {
		name = nameFromURL(target)
	}

	data, err := io.ReadAll(io.LimitReader(resp.Body, maxFetchBytes+1))
	if err != nil {
		return fetchResult{Error: "the download stopped early"}
	}
	if len(data) > maxFetchBytes {
		return fetchResult{Error: "the file is bigger than 60 MB"}
	}

	looksHTML := strings.HasPrefix(strings.ToLower(strings.TrimSpace(string(firstBytes(data, 256)))), "<!doctype html") ||
		strings.HasPrefix(strings.ToLower(strings.TrimSpace(string(firstBytes(data, 256)))), "<html")
	if looksHTML && !isKnownFileExt(name) {
		return fetchResult{Error: "that link opens a web page, not a file. Use a direct download link (for Drive: Share → Anyone with the link, then copy the file link)."}
	}
	if ctype == "" || strings.HasPrefix(ctype, "application/octet-stream") {
		ctype = mime.TypeByExtension(strings.ToLower(filepath.Ext(name)))
	}
	if ctype == "" {
		ctype = "application/octet-stream"
	}
	return fetchResult{
		OK:       true,
		Filename: name,
		MimeType: strings.Split(ctype, ";")[0],
		Size:     len(data),
		Data:     base64.StdEncoding.EncodeToString(data),
	}
}

func firstBytes(b []byte, n int) []byte {
	if len(b) < n {
		return b
	}
	return b[:n]
}

func isKnownFileExt(name string) bool {
	switch strings.ToLower(filepath.Ext(name)) {
	case ".pdf", ".pptx", ".ppt", ".docx", ".doc", ".xlsx", ".xls", ".txt", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".mp4", ".zip":
		return true
	}
	return false
}

func filenameFromDisposition(disp string) string {
	if disp == "" {
		return ""
	}
	if _, params, err := mime.ParseMediaType(disp); err == nil {
		if v, ok := params["filename"]; ok && v != "" {
			return filepath.Base(v)
		}
	}
	// Some servers send filename* only.
	for _, part := range strings.Split(disp, ";") {
		part = strings.TrimSpace(part)
		if strings.HasPrefix(part, "filename=") {
			v := strings.Trim(strings.TrimPrefix(part, "filename="), `"`)
			if v != "" {
				return filepath.Base(v)
			}
		}
	}
	return ""
}

var errNoFile = errors.New("no file")

// openFolder shows the materials folder in the desktop file manager.
func openFolder(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, map[string]any{"ok": false, "error": "POST only"})
		return
	}
	var body struct {
		Path string `json:"path"`
	}
	if err := json.NewDecoder(io.LimitReader(r.Body, 1<<14)).Decode(&body); err != nil || body.Path == "" {
		writeJSON(w, map[string]any{"ok": false, "error": "no path"})
		return
	}
	var cmd *exec.Cmd
	switch runtime.GOOS {
	case "windows":
		cmd = exec.Command("explorer", body.Path)
	case "darwin":
		cmd = exec.Command("open", body.Path)
	default:
		cmd = exec.Command("xdg-open", body.Path)
	}
	if err := cmd.Start(); err != nil {
		writeJSON(w, map[string]any{"ok": false, "error": err.Error()})
		return
	}
	writeJSON(w, map[string]any{"ok": true})
}
