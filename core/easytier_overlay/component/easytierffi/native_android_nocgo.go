//go:build android && !cgo

package easytierffi

import (
	"context"
	"errors"
	"net"
)

// purego's Android loader calls cgo.Dlopen. Gomobile builds enable cgo;
// this file exists so CGO_ENABLED=0 vet does not import that loader.
type Native struct{}

type Session struct{}

func Open(string) (*Native, error) {
	return nil, errAndroidFFINeedsCgo
}

func (n *Native) Close() error { return nil }

func (n *Native) RunNetworkInstance(string) error { return errAndroidFFINeedsCgo }

func (n *Native) RetainNetworkInstances([]string) error { return errAndroidFFINeedsCgo }

func (n *Native) OpenSession(string) (*Session, error) {
	return nil, errAndroidFFINeedsCgo
}

func (s *Session) Close() error { return nil }

func (s *Session) DialContext(context.Context, string, string) (net.Conn, error) {
	return nil, errAndroidFFINeedsCgo
}

func (s *Session) ListenPacket(uint16) (net.PacketConn, error) {
	return nil, errAndroidFFINeedsCgo
}

var errAndroidFFINeedsCgo = errors.New("easytier ffi on android requires cgo")
