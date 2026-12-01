// Package db opens the database, applies the migrations and the TimescaleDB
// policies of config/backend.yaml: storage.
package db

import (
	"context"
	"database/sql"
	"fmt"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/jackc/pgx/v5/stdlib"
	"github.com/pressly/goose/v3"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/migrations"
)

// Open connects, migrates (if configured) and applies the storage policies.
func Open(ctx context.Context, cfg config.Database, storage config.Storage) (*pgxpool.Pool, error) {
	pool, err := pgxpool.New(ctx, cfg.URL)
	if err != nil {
		return nil, fmt.Errorf("database: %w", err)
	}
	if err := pool.Ping(ctx); err != nil {
		pool.Close()
		return nil, fmt.Errorf("database: %w", err)
	}
	if cfg.MigrateOnStart {
		if err := Migrate(ctx, pool); err != nil {
			pool.Close()
			return nil, err
		}
	}
	if err := ApplyPolicies(ctx, pool, storage); err != nil {
		pool.Close()
		return nil, err
	}
	return pool, nil
}

// Migrate applies the embedded goose migrations.
func Migrate(ctx context.Context, pool *pgxpool.Pool) error {
	sqlDB := stdlib.OpenDBFromPool(pool)
	defer func(d *sql.DB) { _ = d.Close() }(sqlDB)
	provider, err := goose.NewProvider(goose.DialectPostgres, sqlDB, migrations.FS)
	if err != nil {
		return fmt.Errorf("migrations: %w", err)
	}
	if _, err := provider.Up(ctx); err != nil {
		return fmt.Errorf("migrations: %w", err)
	}
	return nil
}

// ApplyPolicies sets the hypertable policies from the config. Each start
// replaces them, so a changed setting takes effect without a migration.
func ApplyPolicies(ctx context.Context, pool *pgxpool.Pool, s config.Storage) error {
	steps := []struct {
		what string
		sql  string
		args []any
	}{
		{"chunk interval", `SELECT set_chunk_time_interval('summaries', make_interval(days => $1))`, []any{s.ChunkIntervalDays}},
		{"columnstore", `ALTER TABLE summaries SET (timescaledb.enable_columnstore = true, timescaledb.segmentby = 'vehicle_id')`, nil},
		{"columnstore policy", `CALL remove_columnstore_policy('summaries', if_exists => true)`, nil},
		{"columnstore policy", `CALL add_columnstore_policy('summaries', after => make_interval(days => $1))`, []any{s.CompressAfterDays}},
		{"retention policy", `SELECT remove_retention_policy('summaries', if_exists => true)`, nil},
		{"retention policy", `SELECT add_retention_policy('summaries', make_interval(days => $1))`, []any{s.RetainDays}},
	}
	for _, st := range steps {
		if _, err := pool.Exec(ctx, st.sql, st.args...); err != nil {
			return fmt.Errorf("storage %s: %w", st.what, err)
		}
	}
	return nil
}
