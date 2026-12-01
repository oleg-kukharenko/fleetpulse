// Package migrations embeds the goose SQL migrations into the binaries.
package migrations

import "embed"

// FS holds the migration files.
//
//go:embed *.sql
var FS embed.FS
