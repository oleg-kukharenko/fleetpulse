package config

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"strconv"
	"strings"

	"go.yaml.in/yaml/v3"
)

// Cross-field invariants that JSON Schema cannot express live next to the
// schema in <dir>/schema/<name>.rules.yaml:
//
//	rules:
//	  - lt: [a.b, c.d]       value at a.b <  value at c.d (numbers)
//	  - le: [a.b, c.d]       value at a.b <= value at c.d (numbers)
//	  - unique: [a, b, ...]  the values are pairwise different
const rulesSuffix = ".rules.yaml"

type rulesFile struct {
	Rules []rule `yaml:"rules"`
}

type rule struct {
	Lt     []string `yaml:"lt"`
	Le     []string `yaml:"le"`
	Unique []string `yaml:"unique"`
}

func checkRules(root *yaml.Node, path, label string) error {
	raw, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	var rf rulesFile
	dec := yaml.NewDecoder(bytes.NewReader(raw))
	dec.KnownFields(true)
	if err := dec.Decode(&rf); err != nil {
		return fmt.Errorf("%s: %w", path, err)
	}
	var failures []string
	for i, r := range rf.Rules {
		msg, err := r.check(root)
		if err != nil {
			return fmt.Errorf("%s: rule %d: %w", path, i+1, err)
		}
		if msg != "" {
			failures = append(failures, msg)
		}
	}
	if len(failures) > 0 {
		return fmt.Errorf("%s: invariants violated:\n  %s", label, strings.Join(failures, "\n  "))
	}
	return nil
}

// check returns a failure message, or an error when the rule itself is malformed.
func (r rule) check(root *yaml.Node) (string, error) {
	ops := 0
	for _, set := range [][]string{r.Lt, r.Le, r.Unique} {
		if set != nil {
			ops++
		}
	}
	if ops != 1 {
		return "", errors.New("exactly one of lt, le, unique is required")
	}
	switch {
	case r.Lt != nil, r.Le != nil:
		pair, op := r.Lt, "<"
		if r.Le != nil {
			pair, op = r.Le, "<="
		}
		if len(pair) != 2 {
			return "", fmt.Errorf("%s needs exactly two paths", op)
		}
		a, err := number(root, pair[0])
		if err != nil {
			return "", err
		}
		b, err := number(root, pair[1])
		if err != nil {
			return "", err
		}
		if (op == "<" && a < b) || (op == "<=" && a <= b) {
			return "", nil
		}
		return fmt.Sprintf("%s (%g) %s %s (%g) does not hold", pair[0], a, op, pair[1], b), nil
	default:
		if len(r.Unique) < 2 {
			return "", errors.New("unique needs at least two paths")
		}
		seen := map[string]string{}
		for _, p := range r.Unique {
			n, err := lookup(root, p)
			if err != nil {
				return "", err
			}
			key := canonical(n)
			if prev, dup := seen[key]; dup {
				return fmt.Sprintf("%s and %s have the same value %s", prev, p, n.Value), nil
			}
			seen[key] = p
		}
		return "", nil
	}
}

// Scalar returns the scalar at a dotted path of mapping keys.
func (d *Document) Scalar(path string) (*yaml.Node, error) {
	n, err := lookup(d.Root, path)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", d.label(), err)
	}
	return n, nil
}

// lookup finds the scalar at a dotted path of mapping keys.
func lookup(root *yaml.Node, path string) (*yaml.Node, error) {
	n := root
	for _, key := range strings.Split(path, ".") {
		if n.Kind != yaml.MappingNode {
			return nil, fmt.Errorf("path %s: %s is not a mapping", path, key)
		}
		i := indexOf(n, key)
		if i < 0 {
			return nil, fmt.Errorf("path %s: no key %s", path, key)
		}
		n = n.Content[i+1]
	}
	if n.Kind != yaml.ScalarNode {
		return nil, fmt.Errorf("path %s is not a scalar", path)
	}
	return n, nil
}

func number(root *yaml.Node, path string) (float64, error) {
	n, err := lookup(root, path)
	if err != nil {
		return 0, err
	}
	if n.Tag == "!!int" {
		v, err := strconv.ParseInt(n.Value, 0, 64)
		return float64(v), err
	}
	if n.Tag == "!!float" {
		return strconv.ParseFloat(n.Value, 64)
	}
	return 0, fmt.Errorf("path %s is not a number", path)
}

// canonical makes 0x30 and 48 compare equal.
func canonical(n *yaml.Node) string {
	if n.Tag == "!!int" {
		if v, err := strconv.ParseInt(n.Value, 0, 64); err == nil {
			return "int:" + strconv.FormatInt(v, 10)
		}
	}
	return n.Tag + ":" + n.Value
}
