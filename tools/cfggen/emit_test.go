package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"go.yaml.in/yaml/v3"

	"fleetpulse/pkg/config"
)

// The byte order NimBLE expects for the service UUID, as given in spec §6.11.
func TestUUIDBytesLE(t *testing.T) {
	got := uuidBytesLE("45730001-9a70-41dd-81d8-ae393c8b5e0b")
	want := "0x0b, 0x5e, 0x8b, 0x3c, 0x39, 0xae, 0xd8, 0x81, 0xdd, 0x41, 0x70, 0x9a, 0x01, 0x00, 0x73, 0x45"
	if got != want {
		t.Fatalf("got  %s\nwant %s", got, want)
	}
}

func TestCScalar(t *testing.T) {
	cases := map[string]string{
		"0x69":       "0x69",
		"400000":     "400000",
		"5000000000": "5000000000LL",
		"0.40":       "0.4f",
		"4.0":        "4.0f",
		"true":       "true",
		`"+X"`:       `"+X"`,
	}
	for in, want := range cases {
		var n yaml.Node
		if err := yaml.Unmarshal([]byte(in), &n); err != nil {
			t.Fatal(err)
		}
		got, err := cScalar(n.Content[0])
		if err != nil || got != want {
			t.Errorf("cScalar(%s) = %q, %v; want %q", in, got, err, want)
		}
	}
	var n yaml.Node
	_ = yaml.Unmarshal([]byte(`"привет"`), &n)
	if _, err := cScalar(n.Content[0]); err == nil {
		t.Error("non-ASCII string accepted for C")
	}
}

// The repository itself: configuration is valid and generated files are fresh.
func TestRepositoryConfig(t *testing.T) {
	root := filepath.Join("..", "..")
	if err := validateAll(root); err != nil {
		t.Fatal(err)
	}
	if err := generate(root, true); err != nil {
		t.Fatal(err)
	}
}

// check must notice a hand-edited generated file.
func TestCheckDetectsStaleOutput(t *testing.T) {
	root := t.TempDir()
	src := filepath.Join("..", "..")
	for _, f := range []string{
		"config/protocol.yaml", "config/schema/protocol.schema.yaml", "config/schema/protocol.rules.yaml",
	} {
		copyFile(t, filepath.Join(src, f), filepath.Join(root, f))
	}
	spec := "outputs:\n  - path: out/p.ts\n    emitter: ts_module\n    sources: [protocol]\n"
	writeFile(t, filepath.Join(root, codegenSpec), spec)
	copyFile(t, filepath.Join(src, codegenSch), filepath.Join(root, codegenSch))

	if err := generate(root, false); err != nil {
		t.Fatal(err)
	}
	if err := generate(root, true); err != nil {
		t.Fatalf("fresh output reported stale: %v", err)
	}
	writeFile(t, filepath.Join(root, "out/p.ts"), "// edited by hand\n")
	if err := generate(root, true); err == nil || !strings.Contains(err.Error(), "out/p.ts") {
		t.Fatalf("stale output not detected: %v", err)
	}
}

func copyFile(t *testing.T, from, to string) {
	t.Helper()
	raw, err := os.ReadFile(from)
	if err != nil {
		t.Fatal(err)
	}
	writeFile(t, to, string(raw))
}

func writeFile(t *testing.T, path, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

func TestDartEmitter(t *testing.T) {
	var root yaml.Node
	src := "ble:\n  device_name_prefix: Fleet$Pulse-\n  uuids: {service: 4573}\n  baud: [9600, 38400]\n  ratio: [1, 2.5]\nretry: {multiplier: 2, enabled: true, factor: 1.0}\n"
	if err := yaml.Unmarshal([]byte(src), &root); err != nil {
		t.Fatal(err)
	}
	out, err := emitDart("", output{}, []*config.Document{{Name: "protocol", Root: root.Content[0]}})
	if err != nil {
		t.Fatal(err)
	}
	got := string(out)
	for _, want := range []string{
		"const protocol = Protocol._();",
		"final ProtocolBle ble = const ProtocolBle._();",
		`final String deviceNamePrefix = "Fleet\$Pulse-";`,
		"final List<int> baud = const [9600, 38400];",
		"final List<double> ratio = const [1.0, 2.5];",
		"final ProtocolBleUuids uuids = const ProtocolBleUuids._();",
		"final int multiplier = 2;",
		"final bool enabled = true;",
		"final double factor = 1.0;",
	} {
		if !strings.Contains(got, want) {
			t.Errorf("missing %q in\n%s", want, got)
		}
	}
}
