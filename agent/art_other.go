//go:build !windows

package main

// The player names its picture as a file or web address: fetch it once and shrink it for the phone.

import (
	"bytes"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"image"
	_ "image/gif"
	"image/jpeg"
	_ "image/png"
	"io"
	"net/http"
	"net/url"
	"os"
	"sync"
	"time"
)

var (
	artMu  sync.Mutex
	artURL string
	artNow Art
)

func mediaArt() Art {
	artMu.Lock()
	defer artMu.Unlock()
	return artNow
}

// loadArt returns the id of the picture at u, "" when there is none to show.
func loadArt(u string) string {
	artMu.Lock()
	defer artMu.Unlock()
	if u == artURL {
		return artNow.ID
	}
	artURL, artNow = u, Art{}
	p, err := url.Parse(u)
	if u == "" || err != nil {
		return ""
	}
	var r io.ReadCloser
	switch p.Scheme {
	case "file":
		f, err := os.Open(p.Path)
		if err != nil {
			return ""
		}
		r = f
	case "http", "https":
		res, err := (&http.Client{Timeout: 2 * time.Second}).Get(u)
		if err != nil {
			return ""
		}
		r = res.Body
	default:
		return ""
	}
	defer r.Close()
	img, _, err := image.Decode(io.LimitReader(r, 8<<20))
	if err != nil {
		return ""
	}
	b := img.Bounds()
	side := max(b.Dx(), b.Dy())
	if side == 0 || side > 4096 {
		return ""
	}
	k := min(1, 192/float64(side))
	small := image.NewRGBA(image.Rect(0, 0, int(float64(b.Dx())*k), int(float64(b.Dy())*k)))
	for y := 0; y < small.Bounds().Dy(); y++ {
		for x := 0; x < small.Bounds().Dx(); x++ {
			small.Set(x, y, img.At(b.Min.X+int(float64(x)/k), b.Min.Y+int(float64(y)/k)))
		}
	}
	var out bytes.Buffer
	if jpeg.Encode(&out, small, &jpeg.Options{Quality: 85}) != nil {
		return ""
	}
	data := "data:image/jpeg;base64," + base64.StdEncoding.EncodeToString(out.Bytes())
	sum := sha256.Sum256([]byte(data))
	artNow = Art{ID: hex.EncodeToString(sum[:6]), Data: data}
	return artNow.ID
}
