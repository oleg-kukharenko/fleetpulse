package main

import (
	"encoding/json"
	"fmt"
	"strconv"
	"strings"

	"go.yaml.in/yaml/v3"

	"fleetpulse/pkg/config"
)

// emitDart writes typed Dart: one class per YAML mapping, named after its
// path (protocol.ble.uuids -> ProtocolBleUuids), fields in lowerCamelCase,
// and a top-level `const <source> = <Source>._();`. Lists hold scalars of
// one Dart type; a list of mappings is refused (not needed by the app).
func emitDart(_ string, _ output, sources []*config.Document) ([]byte, error) {
	var b strings.Builder
	b.WriteString(banner("//", sources))
	b.WriteString("// ignore_for_file: public_member_api_docs\n")
	for _, doc := range sources {
		cls := dartPascal(doc.Name)
		fmt.Fprintf(&b, "\nconst %s = %s._();\n", dartCamel(doc.Name), cls)
		if err := dartClass(&b, cls, doc.Root); err != nil {
			return nil, fmt.Errorf("%s: %w", doc.Name, err)
		}
	}
	return []byte(b.String()), nil
}

func dartClass(b *strings.Builder, name string, n *yaml.Node) error {
	if n.Kind != yaml.MappingNode {
		return fmt.Errorf("%s: not a mapping", name)
	}
	var nested []struct {
		name string
		node *yaml.Node
	}
	fmt.Fprintf(b, "\nclass %s {\n  const %s._();\n", name, name)
	for i := 0; i+1 < len(n.Content); i += 2 {
		key, val := n.Content[i].Value, n.Content[i+1]
		field := dartCamel(key)
		switch val.Kind {
		case yaml.MappingNode:
			child := name + dartPascal(key)
			fmt.Fprintf(b, "  final %s %s = const %s._();\n", child, field, child)
			nested = append(nested, struct {
				name string
				node *yaml.Node
			}{child, val})
		case yaml.SequenceNode:
			typ, lit, err := dartList(val)
			if err != nil {
				return fmt.Errorf("%s.%s: %w", name, key, err)
			}
			fmt.Fprintf(b, "  final List<%s> %s = const %s;\n", typ, field, lit)
		case yaml.ScalarNode:
			typ, lit, err := dartScalar(val)
			if err != nil {
				return fmt.Errorf("%s.%s: %w", name, key, err)
			}
			fmt.Fprintf(b, "  final %s %s = %s;\n", typ, field, lit)
		default:
			return fmt.Errorf("%s.%s: unsupported YAML node", name, key)
		}
	}
	b.WriteString("}\n")
	for _, c := range nested {
		if err := dartClass(b, c.name, c.node); err != nil {
			return err
		}
	}
	return nil
}

func dartList(n *yaml.Node) (string, string, error) {
	typ := ""
	items := make([]string, 0, len(n.Content))
	for _, item := range n.Content {
		if item.Kind != yaml.ScalarNode {
			return "", "", fmt.Errorf("lists of mappings are not supported")
		}
		t, lit, err := dartScalar(item)
		if err != nil {
			return "", "", err
		}
		switch {
		case typ == "" || typ == t:
			typ = t
		case (typ == "int" && t == "double") || (typ == "double" && t == "int"):
			typ = "double"
		default:
			return "", "", fmt.Errorf("mixed list of %s and %s", typ, t)
		}
		items = append(items, lit)
	}
	if typ == "" {
		return "", "", fmt.Errorf("empty list: no element type")
	}
	if typ == "double" { // int literals in a double list need a decimal point
		for i, it := range items {
			if !strings.ContainsAny(it, ".eE") {
				items[i] = it + ".0"
			}
		}
	}
	return typ, "[" + strings.Join(items, ", ") + "]", nil
}

func dartScalar(n *yaml.Node) (string, string, error) {
	switch n.Tag {
	case "!!int":
		v, err := strconv.ParseInt(n.Value, 0, 64)
		return "int", strconv.FormatInt(v, 10), err
	case "!!float":
		v, err := strconv.ParseFloat(n.Value, 64)
		s := strconv.FormatFloat(v, 'g', -1, 64)
		if !strings.ContainsAny(s, ".eE") {
			s += ".0"
		}
		return "double", s, err
	case "!!bool":
		return "bool", n.Value, nil
	case "!!str":
		q, err := json.Marshal(n.Value) // JSON escapes are valid Dart; "$" is not interpolated below
		return "String", strings.ReplaceAll(string(q), "$", `\$`), err
	default:
		return "", "", fmt.Errorf("unsupported scalar %s %q", n.Tag, n.Value)
	}
}

func dartWords(s string) []string {
	return strings.FieldsFunc(s, func(r rune) bool { return r == '_' || r == '-' || r == '.' || r == ' ' })
}

func dartPascal(s string) string {
	var b strings.Builder
	for _, w := range dartWords(s) {
		b.WriteString(strings.ToUpper(w[:1]) + w[1:])
	}
	return b.String()
}

func dartCamel(s string) string {
	p := dartPascal(s)
	if p == "" {
		return p
	}
	return strings.ToLower(p[:1]) + p[1:]
}
