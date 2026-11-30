package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const testSchema = `
type: object
additionalProperties: false
required: [server, limits]
properties:
  server:
    type: object
    additionalProperties: false
    properties:
      listen: {type: string}
      token: {type: string}
  limits:
    type: object
    additionalProperties: false
    properties:
      low: {type: number}
      high: {type: number}
      colors: {type: array}
`

const testRules = `
rules:
  - lt: [limits.low, limits.high]
`

// writeTree creates files under a temporary directory and returns it.
func writeTree(t *testing.T, files map[string]string) string {
	t.Helper()
	dir := t.TempDir()
	for name, content := range files {
		path := filepath.Join(dir, name)
		if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	return dir
}

func baseTree(app string, extra map[string]string) map[string]string {
	files := map[string]string{
		"app.yaml":               app,
		"schema/app.schema.yaml": testSchema,
		"schema/app.rules.yaml":  testRules,
	}
	for k, v := range extra {
		files[k] = v
	}
	return files
}

const goodApp = `
server: {listen: ":8080", token: "${TOKEN}"}
limits: {low: 1, high: 2}
`

type appConfig struct {
	Server struct {
		Listen string `yaml:"listen"`
		Token  string `yaml:"token"`
	} `yaml:"server"`
	Limits struct {
		Low    float64  `yaml:"low"`
		High   float64  `yaml:"high"`
		Colors []string `yaml:"colors"`
	} `yaml:"limits"`
}

func lookupFrom(m map[string]string) func(string) (string, bool) {
	return func(k string) (string, bool) { v, ok := m[k]; return v, ok }
}

func TestOverlayMergesDeep(t *testing.T) {
	dir := writeTree(t, baseTree(goodApp, map[string]string{
		"env/dev/app.yaml": "limits: {high: 5}\n",
	}))
	doc, err := Load(dir, "app", "dev")
	if err != nil {
		t.Fatal(err)
	}
	var c appConfig
	if err := doc.DecodeWith(&c, lookupFrom(map[string]string{"TOKEN": "s3cret"})); err != nil {
		t.Fatal(err)
	}
	if c.Limits.Low != 1 || c.Limits.High != 5 || c.Server.Listen != ":8080" || c.Server.Token != "s3cret" {
		t.Fatalf("merged config: %+v", c)
	}
}

func TestUnknownKeyRejectedBySchema(t *testing.T) {
	dir := writeTree(t, baseTree(goodApp+"extra: 1\n", nil))
	if _, err := Load(dir, "app", ""); err == nil {
		t.Fatal("unknown top-level key accepted")
	}
}

func TestUnknownEnvironmentRejected(t *testing.T) {
	dir := writeTree(t, baseTree(goodApp, map[string]string{"env/dev/app.yaml": "limits: {high: 5}\n"}))
	if _, err := Load(dir, "app", "prod"); err == nil {
		t.Fatal("unknown environment accepted")
	}
}

func TestInvariantViolated(t *testing.T) {
	dir := writeTree(t, baseTree(goodApp, map[string]string{"env/dev/app.yaml": "limits: {high: 0.5}\n"}))
	_, err := Load(dir, "app", "dev")
	if err == nil || !strings.Contains(err.Error(), "limits.low") {
		t.Fatalf("lt invariant not enforced: %v", err)
	}
}

func TestMissingEnvVariable(t *testing.T) {
	dir := writeTree(t, baseTree(goodApp, nil))
	doc, err := Load(dir, "app", "")
	if err != nil {
		t.Fatal(err)
	}
	if refs := doc.EnvRefs(); len(refs) != 1 || refs[0] != "server.token" {
		t.Fatalf("EnvRefs = %v", refs)
	}
	var c appConfig
	err = doc.DecodeWith(&c, lookupFrom(nil))
	if err == nil || !strings.Contains(err.Error(), "TOKEN") {
		t.Fatalf("missing variable not reported: %v", err)
	}
}

func TestAliasesExpandedAndMergeKeysRejected(t *testing.T) {
	app := "server: {listen: &l \":1\", token: *l}\nlimits: {low: 1, high: 2}\n"
	dir := writeTree(t, baseTree(app, nil))
	doc, err := Load(dir, "app", "")
	if err != nil {
		t.Fatal(err)
	}
	var c appConfig
	if err := doc.DecodeWith(&c, lookupFrom(nil)); err != nil || c.Server.Token != ":1" {
		t.Fatalf("alias not expanded: %+v %v", c, err)
	}

	bad := "base: &b {low: 1, high: 2}\nserver: {listen: x}\nlimits: {<<: *b}\n"
	dir = writeTree(t, baseTree(bad, nil))
	if _, err := Load(dir, "app", ""); err == nil || !strings.Contains(err.Error(), "merge keys") {
		t.Fatalf("merge key accepted: %v", err)
	}
}
