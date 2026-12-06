package core

import (
	"bytes"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestHandleDownloadDirectProfileSuccess(t *testing.T) {
	var gotUA, gotAuth string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotUA = r.Header.Get("User-Agent")
		gotAuth = r.Header.Get("Authorization")
		w.Header().Set("Content-Disposition", `attachment; filename="demo.yaml"`)
		w.Header().Set("Subscription-Userinfo", "upload=1; download=2; total=10; expire=0")
		_, _ = w.Write([]byte("proxies: []\n"))
	}))
	defer server.Close()

	res, err := handleDownloadDirectProfile(DirectDownloadParams{
		URL: server.URL,
		Headers: map[string]string{
			"User-Agent":    "FlClash-Test",
			"Authorization": "Basic dXNlcjpwYXNz",
			"Connection":    "close",
		},
	})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if gotUA != "FlClash-Test" {
		t.Fatalf("expected UA FlClash-Test, got %q", gotUA)
	}
	if gotAuth != "Basic dXNlcjpwYXNz" {
		t.Fatalf("expected Authorization header forwarded, got %q", gotAuth)
	}
	if string(res.Body) != "proxies: []\n" {
		t.Fatalf("unexpected body: %q", string(res.Body))
	}
	if got := res.Headers["content-disposition"]; len(got) != 1 || !strings.Contains(got[0], "demo.yaml") {
		t.Fatalf("unexpected content-disposition header: %v", got)
	}
	if got := res.Headers["subscription-userinfo"]; len(got) != 1 || !strings.Contains(got[0], "total=10") {
		t.Fatalf("unexpected subscription-userinfo header: %v", got)
	}
}

func TestHandleDownloadDirectProfileHttpError(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusForbidden)
	}))
	defer server.Close()

	_, err := handleDownloadDirectProfile(DirectDownloadParams{URL: server.URL})
	if err == nil || !strings.Contains(err.Error(), "HTTP 403") {
		t.Fatalf("expected HTTP 403 error, got %v", err)
	}
}

func TestHandleDownloadDirectProfileSkipCertVerify(t *testing.T) {
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = w.Write([]byte("ok"))
	}))
	defer server.Close()

	if _, err := handleDownloadDirectProfile(DirectDownloadParams{
		URL:            server.URL,
		SkipCertVerify: false,
	}); err == nil {
		t.Fatalf("expected TLS verification failure for self-signed cert")
	}

	res, err := handleDownloadDirectProfile(DirectDownloadParams{
		URL:            server.URL,
		SkipCertVerify: true,
	})
	if err != nil {
		t.Fatalf("expected SkipCertVerify to succeed, got %v", err)
	}
	if !bytes.Equal(res.Body, []byte("ok")) {
		t.Fatalf("unexpected body: %q", string(res.Body))
	}
}
