// Command cfggen validates FleetPulse configuration and generates code from it.
//
//	cfggen [-root DIR] validate   every document in every environment: schema,
//	                              invariants, overlays without a base document
//	cfggen [-root DIR] generate   write every output of config/codegen/codegen.yaml
//	cfggen [-root DIR] check      fail if any committed output differs from a
//	                              fresh generation (used by CI)
package main

import (
	"bytes"
	"errors"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"slices"

	"fleetpulse/pkg/config"
)

const (
	configDir   = "config"
	codegenSpec = "config/codegen/codegen.yaml"
	codegenSch  = "config/codegen/codegen.schema.yaml"
)

func main() {
	root := flag.String("root", ".", "repository root")
	flag.Usage = func() {
		fmt.Fprintln(os.Stderr, "usage: cfggen [-root DIR] validate|generate|check")
		flag.PrintDefaults()
	}
	flag.Parse()
	if flag.NArg() != 1 {
		flag.Usage()
		os.Exit(2)
	}
	var err error
	switch flag.Arg(0) {
	case "validate":
		err = validateAll(*root)
	case "generate":
		err = generate(*root, false)
	case "check":
		err = generate(*root, true)
	default:
		flag.Usage()
		os.Exit(2)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "cfggen:", err)
		os.Exit(1)
	}
}

func validateAll(root string) error {
	dir := filepath.Join(root, configDir)
	names, err := config.Names(dir)
	if err != nil {
		return err
	}
	envs, err := config.Envs(dir)
	if err != nil {
		return err
	}
	var errs []error
	for _, env := range envs {
		overlays, err := config.Overlays(dir, env)
		if err != nil {
			return err
		}
		for _, o := range overlays {
			if !slices.Contains(names, o) {
				errs = append(errs, fmt.Errorf("config/env/%s/%s.yaml: no base document config/%s.yaml", env, o, o))
			}
		}
	}
	checked := 0
	for _, name := range names {
		for _, env := range append([]string{""}, envs...) {
			if _, err := config.Load(dir, name, env); err != nil {
				errs = append(errs, err)
			}
			checked++
		}
	}
	if _, err := loadSpec(root); err != nil {
		errs = append(errs, err)
	}
	if err := errors.Join(errs...); err != nil {
		return err
	}
	fmt.Printf("config: %d documents x %d environments (+ base) valid\n", len(names), len(envs))
	return nil
}

type spec struct {
	Outputs []output `yaml:"outputs"`
}

type output struct {
	Path     string         `yaml:"path"`
	Emitter  string         `yaml:"emitter"`
	Template string         `yaml:"template"`
	Sources  []string       `yaml:"sources"`
	Options  map[string]any `yaml:"options"`
}

func loadSpec(root string) (*spec, error) {
	doc, err := config.LoadFile(filepath.Join(root, codegenSpec), filepath.Join(root, codegenSch))
	if err != nil {
		return nil, err
	}
	var s spec
	if err := doc.DecodeWith(&s, func(string) (string, bool) { return "", false }); err != nil {
		return nil, err
	}
	return &s, nil
}

func generate(root string, check bool) error {
	s, err := loadSpec(root)
	if err != nil {
		return err
	}
	docs := map[string]*config.Document{}
	var stale []string
	for _, out := range s.Outputs {
		var sources []*config.Document
		for _, name := range out.Sources {
			doc, ok := docs[name]
			if !ok {
				doc, err = config.Load(filepath.Join(root, configDir), name, "")
				if err != nil {
					return err
				}
				if refs := doc.EnvRefs(); len(refs) > 0 {
					return fmt.Errorf("%s: config/%s.yaml references the environment (%v); secrets are never generated into code", out.Path, name, refs)
				}
				docs[name] = doc
			}
			sources = append(sources, doc)
		}
		emit, ok := emitters[out.Emitter]
		if !ok {
			return fmt.Errorf("%s: unknown emitter %q", out.Path, out.Emitter)
		}
		content, err := emit(root, out, sources)
		if err != nil {
			return fmt.Errorf("%s: %w", out.Path, err)
		}
		target := filepath.Join(root, out.Path)
		if check {
			current, err := os.ReadFile(target)
			if err != nil || !bytes.Equal(current, content) {
				stale = append(stale, out.Path)
			}
			continue
		}
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return err
		}
		if err := os.WriteFile(target, content, 0o644); err != nil {
			return err
		}
		fmt.Println("generated", out.Path)
	}
	if len(stale) > 0 {
		return fmt.Errorf("generated files are out of date (run tools/generate.sh): %v", stale)
	}
	if check {
		fmt.Printf("generated files: %d up to date\n", len(s.Outputs))
	}
	return nil
}
