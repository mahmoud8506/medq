//go:build !windows

package main

// hideConsole does nothing outside Windows.
func hideConsole() {}
