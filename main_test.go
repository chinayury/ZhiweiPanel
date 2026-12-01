package main

import (
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/zhiwei/panel/internal/store"
	"golang.org/x/crypto/bcrypt"
)

func TestAdminPasswordFile(t *testing.T) {
	dir := t.TempDir()
	db, err := store.Open(filepath.Join(dir, "panel.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	path := filepath.Join(dir, "initial-admin-password")
	const username = "file-admin"
	if err := ensureAdminFromFile(db, username, path); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("expected missing bootstrap file error, got %v", err)
	}
	if err := os.WriteFile(path, nil, 0600); err != nil {
		t.Fatal(err)
	}
	if err := ensureAdminFromFile(db, username, path); err == nil {
		t.Fatal("empty bootstrap file accepted")
	}
	const password = "  test' \" $x %n \\ 口令\r\n"
	if err := os.WriteFile(path, []byte(password), 0600); err != nil {
		t.Fatal(err)
	}
	if err := ensureAdminFromFile(db, username, path); err != nil {
		t.Fatal(err)
	}
	hash, role, err := db.GetUser(username)
	if err != nil || role != "admin" || bcrypt.CompareHashAndPassword([]byte(hash), []byte(password)) != nil {
		t.Fatal("bootstrap file did not initialize the expected account")
	}
	if err := os.Remove(path); err != nil {
		t.Fatal(err)
	}
	if err := ensureAdminFromFile(db, username, path); err != nil {
		t.Fatal(err)
	}
}
