package backup

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"testing"

	"github.com/zhiwei/panel/internal/model"
	"github.com/zhiwei/panel/internal/service"
)

var errArchiveWrite = errors.New("injected archive write failure")

type limitedWriter struct {
	remaining int
}

func (w *limitedWriter) Write(p []byte) (int, error) {
	if len(p) > w.remaining {
		return 0, errArchiveWrite
	}
	w.remaining -= len(p)
	return len(p), nil
}

func archiveTestSite(t *testing.T) *model.Site {
	t.Helper()
	root := t.TempDir()
	if err := os.WriteFile(filepath.Join(root, "index.html"), []byte("backup content"), 0644); err != nil {
		t.Fatal(err)
	}
	return &model.Site{
		Root:    model.RootConf{Path: root},
		Domains: model.DomainList{""}, // Skip nginx.conf so archives are deterministic.
	}
}

func TestBackupSiteTarGzCompleteArchive(t *testing.T) {
	var out bytes.Buffer
	if err := backupSiteTarGz(context.Background(), &out, archiveTestSite(t), &service.Service{}); err != nil {
		t.Fatalf("backupSiteTarGz() error = %v", err)
	}

	gz, err := gzip.NewReader(&out)
	if err != nil {
		t.Fatal(err)
	}
	defer gz.Close()
	tr := tar.NewReader(gz)
	found := false
	for {
		hdr, err := tr.Next()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			t.Fatal(err)
		}
		if hdr.Name == "site/index.html" {
			body, err := io.ReadAll(tr)
			if err != nil {
				t.Fatal(err)
			}
			if string(body) != "backup content" {
				t.Fatalf("index.html content = %q", body)
			}
			found = true
		}
	}
	if !found {
		t.Fatal("archive does not contain site/index.html")
	}
}

func TestBackupSiteTarGzCloseErrors(t *testing.T) {
	site := archiveTestSite(t)
	var complete bytes.Buffer
	if err := backupSiteTarGz(context.Background(), &complete, site, &service.Service{}); err != nil {
		t.Fatal(err)
	}
	size := complete.Len()

	for _, tc := range []struct {
		name    string
		limit   int
		wantErr bool
	}{
		{name: "exact size", limit: size},
		{name: "gzip footer fails", limit: size - 8, wantErr: true},
		{name: "partial gzip footer fails", limit: size - 1, wantErr: true},
		{name: "first write fails", limit: 0, wantErr: true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			err := backupSiteTarGz(context.Background(), &limitedWriter{remaining: tc.limit}, site, &service.Service{})
			if tc.wantErr && !errors.Is(err, errArchiveWrite) {
				t.Fatalf("error = %v, want injected write failure", err)
			}
			if !tc.wantErr && err != nil {
				t.Fatalf("unexpected error = %v", err)
			}
		})
	}
}

func TestBackupSiteTarGzJoinsContextAndCloseErrors(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	err := backupSiteTarGz(ctx, &limitedWriter{}, archiveTestSite(t), &service.Service{})
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("error = %v, want context.Canceled", err)
	}
	if !errors.Is(err, errArchiveWrite) {
		t.Fatalf("error = %v, want injected write failure", err)
	}
}
