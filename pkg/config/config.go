// Package config loads FleetPulse YAML configuration.
//
// Layout of a configuration directory:
//
//	<dir>/<name>.yaml                 base document
//	<dir>/env/<env>/<name>.yaml       optional overlay for an environment
//	<dir>/schema/<name>.schema.yaml   JSON Schema (2020-12) written in YAML
//
// Overlays are deep-merged into the base (mappings merge key by key, any
// other node replaces). The merged document is validated against its schema.
// Secrets are never stored in YAML: a string value may reference the process
// environment as ${VAR}; references are resolved only when a document is
// decoded for a running service, and a missing variable is an error.
package config

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"sort"
	"strings"

	"github.com/santhosh-tekuri/jsonschema/v6"
	"go.yaml.in/yaml/v3"
)

const (
	fileExt      = ".yaml"
	schemaSuffix = ".schema.yaml"
	schemaDir    = "schema"
	envDir       = "env"
)

// envRef matches a ${VAR} reference inside a string scalar.
var envRef = regexp.MustCompile(`\$\{([A-Z][A-Z0-9_]*)\}`)

// Document is a merged and schema-validated configuration document.
type Document struct {
	Name string
	Env  string
	// Root is the top-level mapping node; key order follows the YAML source.
	Root *yaml.Node
}

// Load reads the base document <dir>/<name>.yaml, merges the overlay for env
// (if env is non-empty and the overlay exists) and validates the result
// against <dir>/schema/<name>.schema.yaml.
func Load(dir, name, env string) (*Document, error) {
	root, err := readMapping(filepath.Join(dir, name+fileExt))
	if err != nil {
		return nil, err
	}
	if env != "" {
		envs, err := Envs(dir)
		if err != nil {
			return nil, err
		}
		if !slices.Contains(envs, env) {
			return nil, fmt.Errorf("config: unknown environment %q (known: %s)", env, strings.Join(envs, ", "))
		}
		overlayPath := filepath.Join(dir, envDir, env, name+fileExt)
		if _, statErr := os.Stat(overlayPath); statErr == nil {
			overlay, err := readMapping(overlayPath)
			if err != nil {
				return nil, err
			}
			merge(root, overlay)
		} else if !errors.Is(statErr, os.ErrNotExist) {
			return nil, statErr
		}
	}
	doc := &Document{Name: name, Env: env, Root: root}
	if err := validate(doc.Root, filepath.Join(dir, schemaDir, name+schemaSuffix), doc.label()); err != nil {
		return nil, err
	}
	if err := checkRules(doc.Root, filepath.Join(dir, schemaDir, name+rulesSuffix), doc.label()); err != nil {
		return nil, err
	}
	return doc, nil
}

// LoadFile reads a standalone YAML document and validates it against schemaPath.
func LoadFile(path, schemaPath string) (*Document, error) {
	root, err := readMapping(path)
	if err != nil {
		return nil, err
	}
	if err := validate(root, schemaPath, path); err != nil {
		return nil, err
	}
	name := strings.TrimSuffix(filepath.Base(path), fileExt)
	return &Document{Name: name, Root: root}, nil
}

// Names lists base document names in dir (every <name>.yaml file).
func Names(dir string) ([]string, error) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil, err
	}
	var names []string
	for _, e := range entries {
		if e.Type().IsRegular() && strings.HasSuffix(e.Name(), fileExt) {
			names = append(names, strings.TrimSuffix(e.Name(), fileExt))
		}
	}
	sort.Strings(names)
	return names, nil
}

// Envs lists environment names (sub-directories of <dir>/env).
func Envs(dir string) ([]string, error) {
	entries, err := os.ReadDir(filepath.Join(dir, envDir))
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var envs []string
	for _, e := range entries {
		if e.IsDir() {
			envs = append(envs, e.Name())
		}
	}
	sort.Strings(envs)
	return envs, nil
}

// Overlays lists the overlay files of env as document names; a name without
// a base document is a configuration error the caller should report.
func Overlays(dir, env string) ([]string, error) {
	return Names(filepath.Join(dir, envDir, env))
}

// Value decodes the document (without resolving ${VAR}) into generic Go
// values: map[string]any, []any and scalars.
func (d *Document) Value() (any, error) {
	var v any
	if err := d.Root.Decode(&v); err != nil {
		return nil, fmt.Errorf("%s: %w", d.label(), err)
	}
	return v, nil
}

// EnvRefs returns the dotted paths of every value that references the
// process environment. Generators use it to refuse baking secrets into code.
func (d *Document) EnvRefs() []string {
	var refs []string
	walk(d.Root, nil, func(path []string, n *yaml.Node) {
		if n.Kind == yaml.ScalarNode && envRef.MatchString(n.Value) {
			refs = append(refs, strings.Join(path, "."))
		}
	})
	return refs
}

// Decode resolves ${VAR} references from the process environment and decodes
// the document into v. Unknown keys are an error.
func (d *Document) Decode(v any) error {
	return d.DecodeWith(v, os.LookupEnv)
}

// DecodeSubset is Decode for a consumer of a part of the document: keys
// absent from v are ignored. The schema check at Load still rejects unknown
// or misspelt keys in the file itself.
func (d *Document) DecodeSubset(v any) error {
	root, err := resolveEnv(d.Root, os.LookupEnv)
	if err != nil {
		return fmt.Errorf("%s: %w", d.label(), err)
	}
	if err := root.Decode(v); err != nil {
		return fmt.Errorf("%s: %w", d.label(), err)
	}
	return nil
}

// DecodeWith is Decode with an explicit environment lookup.
func (d *Document) DecodeWith(v any, lookup func(string) (string, bool)) error {
	root, err := resolveEnv(d.Root, lookup)
	if err != nil {
		return fmt.Errorf("%s: %w", d.label(), err)
	}
	raw, err := yaml.Marshal(root)
	if err != nil {
		return err
	}
	dec := yaml.NewDecoder(bytes.NewReader(raw))
	dec.KnownFields(true)
	if err := dec.Decode(v); err != nil {
		return fmt.Errorf("%s: %w", d.label(), err)
	}
	return nil
}

func (d *Document) label() string {
	if d.Env == "" {
		return d.Name
	}
	return d.Name + "@" + d.Env
}

func readMapping(path string) (*yaml.Node, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var doc yaml.Node
	if err := yaml.Unmarshal(raw, &doc); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	if doc.Kind != yaml.DocumentNode || len(doc.Content) != 1 || doc.Content[0].Kind != yaml.MappingNode {
		return nil, fmt.Errorf("%s: top level must be a mapping", path)
	}
	root := expandAliases(doc.Content[0])
	if err := rejectMergeKeys(root, path); err != nil {
		return nil, err
	}
	return root, nil
}

// expandAliases replaces every alias (*name) by a copy of its anchored node,
// so that merging, walking and code generation see plain values only.
func expandAliases(n *yaml.Node) *yaml.Node {
	if n.Kind == yaml.AliasNode {
		return expandAliases(n.Alias)
	}
	c := *n
	c.Anchor = ""
	c.Content = make([]*yaml.Node, len(n.Content))
	for i, child := range n.Content {
		c.Content[i] = expandAliases(child)
	}
	return &c
}

// rejectMergeKeys forbids the "<<" merge key: overlays are the one way to
// combine documents, and "<<" would hide keys from the schema check.
func rejectMergeKeys(n *yaml.Node, path string) error {
	if n.Kind == yaml.MappingNode {
		for i := 0; i+1 < len(n.Content); i += 2 {
			if n.Content[i].Tag == "!!merge" {
				return fmt.Errorf("%s:%d: merge keys (<<) are not allowed", path, n.Content[i].Line)
			}
		}
	}
	for _, child := range n.Content {
		if err := rejectMergeKeys(child, path); err != nil {
			return err
		}
	}
	return nil
}

// merge deep-merges overlay into base. Both must be mapping nodes.
func merge(base, overlay *yaml.Node) {
	for i := 0; i+1 < len(overlay.Content); i += 2 {
		key, val := overlay.Content[i], overlay.Content[i+1]
		j := indexOf(base, key.Value)
		switch {
		case j < 0:
			base.Content = append(base.Content, key, val)
		case base.Content[j+1].Kind == yaml.MappingNode && val.Kind == yaml.MappingNode:
			merge(base.Content[j+1], val)
		default:
			base.Content[j+1] = val
		}
	}
}

func indexOf(mapping *yaml.Node, key string) int {
	for i := 0; i+1 < len(mapping.Content); i += 2 {
		if mapping.Content[i].Value == key {
			return i
		}
	}
	return -1
}

// walk visits every value node with its dotted path (sequence items use their index).
func walk(n *yaml.Node, path []string, visit func([]string, *yaml.Node)) {
	switch n.Kind {
	case yaml.MappingNode:
		for i := 0; i+1 < len(n.Content); i += 2 {
			walk(n.Content[i+1], appendPath(path, n.Content[i].Value), visit)
		}
	case yaml.SequenceNode:
		for i, item := range n.Content {
			walk(item, appendPath(path, fmt.Sprint(i)), visit)
		}
	default:
		visit(path, n)
	}
}

func appendPath(path []string, elem string) []string {
	out := make([]string, len(path), len(path)+1)
	copy(out, path)
	return append(out, elem)
}

// resolveEnv returns a deep copy of n with ${VAR} references substituted.
func resolveEnv(n *yaml.Node, lookup func(string) (string, bool)) (*yaml.Node, error) {
	var missing []string
	out := clone(n)
	walk(out, nil, func(_ []string, s *yaml.Node) {
		if s.Kind != yaml.ScalarNode {
			return
		}
		s.Value = envRef.ReplaceAllStringFunc(s.Value, func(ref string) string {
			name := envRef.FindStringSubmatch(ref)[1]
			v, ok := lookup(name)
			if !ok {
				missing = append(missing, name)
			}
			return v
		})
	})
	if len(missing) > 0 {
		sort.Strings(missing)
		return nil, fmt.Errorf("unset environment variables: %s", strings.Join(missing, ", "))
	}
	return out, nil
}

func clone(n *yaml.Node) *yaml.Node {
	c := *n
	c.Content = make([]*yaml.Node, len(n.Content))
	for i, child := range n.Content {
		c.Content[i] = clone(child)
	}
	return &c
}

// toJSONValue converts a YAML node to the value model expected by the
// JSON Schema validator.
func toJSONValue(n *yaml.Node) (any, error) {
	var generic any
	if err := n.Decode(&generic); err != nil {
		return nil, err
	}
	raw, err := json.Marshal(generic)
	if err != nil {
		return nil, err
	}
	return jsonschema.UnmarshalJSON(bytes.NewReader(raw))
}

func validate(root *yaml.Node, schemaPath, label string) error {
	schemaRoot, err := readMapping(schemaPath)
	if err != nil {
		return fmt.Errorf("%s: schema: %w", label, err)
	}
	schemaDoc, err := toJSONValue(schemaRoot)
	if err != nil {
		return fmt.Errorf("%s: schema: %w", label, err)
	}
	abs, err := filepath.Abs(schemaPath)
	if err != nil {
		return err
	}
	url := "file://" + filepath.ToSlash(abs)
	c := jsonschema.NewCompiler()
	c.DefaultDraft(jsonschema.Draft2020)
	c.AssertFormat()
	if err := c.AddResource(url, schemaDoc); err != nil {
		return fmt.Errorf("%s: schema: %w", label, err)
	}
	sch, err := c.Compile(url)
	if err != nil {
		return fmt.Errorf("%s: schema: %w", label, err)
	}
	inst, err := toJSONValue(root)
	if err != nil {
		return fmt.Errorf("%s: %w", label, err)
	}
	if err := sch.Validate(inst); err != nil {
		return fmt.Errorf("%s: %w", label, err)
	}
	return nil
}
