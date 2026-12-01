package live

import (
	"context"
	"encoding/json"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
)

func TestHubDeliversToClients(t *testing.T) {
	h := NewHub(8, time.Second)
	srv := httptest.NewServer(h)
	defer srv.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, resp, err := websocket.Dial(ctx, "ws"+strings.TrimPrefix(srv.URL, "http"), nil)
	if err != nil {
		t.Fatal(err)
	}
	if resp.Body != nil {
		_ = resp.Body.Close()
	}
	defer func() { _ = conn.CloseNow() }()
	for h.Clients() == 0 {
		time.Sleep(5 * time.Millisecond)
	}
	h.Publish(Message{Type: "event", Data: Event{Type: "IMPACT"}})
	_, b, err := conn.Read(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var got struct {
		Type string `json:"type"`
		Data Event  `json:"data"`
	}
	if err := json.Unmarshal(b, &got); err != nil || got.Type != "event" || got.Data.Type != "IMPACT" {
		t.Fatalf("got %s (%v)", b, err)
	}
}

func TestSlowClientDoesNotBlock(t *testing.T) {
	h := NewHub(1, time.Second)
	c := make(chan []byte, 1)
	h.clients[c] = struct{}{}
	done := make(chan struct{})
	go func() {
		for range 100 {
			h.Publish(Message{Type: "summary"})
		}
		close(done)
	}()
	select {
	case <-done:
	case <-time.After(time.Second):
		t.Fatal("Publish blocked on a full client")
	}
}
