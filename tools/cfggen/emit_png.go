package main

import (
	"bytes"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"strconv"
	"strings"

	"golang.org/x/image/vector"

	"fleetpulse/pkg/config"
)

// markBox is the coordinate box of the mark polygons in brand.yaml.
const markBox = 128.0

// emitMarkPNG rasterises the brand mark (logo.mark_disc_r, mark_sail_back and mark_sail of brand.yaml)
// into a square PNG — launcher icons and other raster uses, from the same
// source as the SVGs. Options: size_px, padding_pct (mark inset), background
// ("#RRGGBB" or "none"), corner_pct (rounded background, % of the size).
func emitMarkPNG(_ string, out output, sources []*config.Document) ([]byte, error) {
	if len(sources) != 1 || sources[0].Name != "brand" {
		return nil, fmt.Errorf("mark_png: sources must be [brand]")
	}
	v, err := sources[0].Value()
	if err != nil {
		return nil, err
	}
	logo, _ := v.(map[string]any)["logo"].(map[string]any)
	size, err := optInt(out.Options, "size_px")
	if err != nil {
		return nil, err
	}
	pad, err := optInt(out.Options, "padding_pct")
	if err != nil {
		return nil, err
	}
	corner, err := optInt(out.Options, "corner_pct")
	if err != nil {
		return nil, err
	}
	bgName, _ := out.Options["background"].(string)

	img := image.NewRGBA(image.Rect(0, 0, size, size))
	if bgName != "none" {
		bg, err := hexColor(bgName)
		if err != nil {
			return nil, fmt.Errorf("mark_png background: %w", err)
		}
		fill(img, roundedRect(float32(size), float32(size)*float32(corner)/100), bg)
	}
	inset := float64(size) * float64(pad) / 100
	k := (float64(size) - 2*inset) / markBox
	place := func(x, y any) (float32, float32) {
		return float32(inset + toF(x)*k), float32(inset + toF(y)*k)
	}
	// the disc
	disc, err := hexColor(fmt.Sprint(logo["disc"]))
	if err != nil {
		return nil, err
	}
	r := vector.NewRasterizer(size, size)
	cx, cy := place(markBox/2, markBox/2)
	rad := float32(toF(logo["mark_disc_r"]) * k)
	const kappa = 0.5522847498 // a circle from four cubic quarter arcs
	r.MoveTo(cx+rad, cy)
	r.CubeTo(cx+rad, cy+rad*kappa, cx+rad*kappa, cy+rad, cx, cy+rad)
	r.CubeTo(cx-rad*kappa, cy+rad, cx-rad, cy+rad*kappa, cx-rad, cy)
	r.CubeTo(cx-rad, cy-rad*kappa, cx-rad*kappa, cy-rad, cx, cy-rad)
	r.CubeTo(cx+rad*kappa, cy-rad, cx+rad, cy-rad*kappa, cx+rad, cy)
	r.ClosePath()
	fill(img, r, disc)
	// the sails, back then front: start point, then cubic segments
	for _, part := range []struct{ path, colour string }{{"mark_sail_back", "sail_back"}, {"mark_sail", "sail"}} {
		pts, ok := logo[part.path].([]any)
		if !ok || len(pts) < 8 || (len(pts)-2)%6 != 0 {
			return nil, fmt.Errorf("mark_png: brand.logo.%s is not a cubic path", part.path)
		}
		col, err := hexColor(fmt.Sprint(logo[part.colour]))
		if err != nil {
			return nil, err
		}
		r := vector.NewRasterizer(size, size)
		r.MoveTo(place(pts[0], pts[1]))
		for i := 2; i < len(pts); i += 6 {
			x1, y1 := place(pts[i], pts[i+1])
			x2, y2 := place(pts[i+2], pts[i+3])
			x3, y3 := place(pts[i+4], pts[i+5])
			r.CubeTo(x1, y1, x2, y2, x3, y3)
		}
		r.ClosePath()
		fill(img, r, col)
	}
	var b bytes.Buffer
	if err := png.Encode(&b, img); err != nil {
		return nil, err
	}
	return b.Bytes(), nil
}

func toF(v any) float64 {
	switch n := v.(type) {
	case float64:
		return n
	case int:
		return float64(n)
	}
	f, _ := strconv.ParseFloat(fmt.Sprint(v), 64)
	return f
}

func optInt(o map[string]any, key string) (int, error) {
	switch n := o[key].(type) {
	case int:
		return n, nil
	case float64:
		return int(n), nil
	}
	return 0, fmt.Errorf("mark_png: options.%s must be a number", key)
}

func hexColor(s string) (color.RGBA, error) {
	s = strings.TrimPrefix(s, "#")
	if len(s) != 6 {
		return color.RGBA{}, fmt.Errorf("colour %q is not #RRGGBB", s)
	}
	n, err := strconv.ParseUint(s, 16, 32)
	if err != nil {
		return color.RGBA{}, err
	}
	return color.RGBA{uint8(n >> 16), uint8(n >> 8), uint8(n), 0xFF}, nil
}

// fill paints the rasteriser's coverage in a solid colour over img.
func fill(img *image.RGBA, r *vector.Rasterizer, c color.RGBA) {
	r.Draw(img, img.Bounds(), image.NewUniform(c), image.Point{})
}

// roundedRect is a size x size square with corners of radius rad.
func roundedRect(size, rad float32) *vector.Rasterizer {
	r := vector.NewRasterizer(int(size), int(size))
	const k = 0.5523 // cubic approximation of a quarter circle
	r.MoveTo(rad, 0)
	r.LineTo(size-rad, 0)
	r.CubeTo(size-rad+rad*k, 0, size, rad-rad*k, size, rad)
	r.LineTo(size, size-rad)
	r.CubeTo(size, size-rad+rad*k, size-rad+rad*k, size, size-rad, size)
	r.LineTo(rad, size)
	r.CubeTo(rad-rad*k, size, 0, size-rad+rad*k, 0, size-rad)
	r.LineTo(0, rad)
	r.CubeTo(0, rad-rad*k, rad-rad*k, 0, rad, 0)
	r.ClosePath()
	return r
}
