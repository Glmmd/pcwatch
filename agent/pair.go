package main

import (
	"fmt"
	"net"
	"net/http"
	"net/url"
	"os/exec"
	"runtime"
	"sort"
	"strings"

	qrcode "github.com/skip2/go-qrcode"
)

var virtualNames = []string{"vethernet", "wsl", "docker", "veth", "virbr", "br-", "vmware", "vmnet", "virtualbox", "vboxnet", "hyper-v", "tailscale", "zerotier", "loopback", "tun", "tap", "utun"}

// Candidate LAN addresses for the phone to try, most likely first (192.168/16, then 10/8, then 172.16/12).
func pairHosts() []string {
	type c struct {
		ip   string
		rank int
	}
	var cs []c
	ifs, _ := net.Interfaces()
	for _, i := range ifs {
		if i.Flags&net.FlagUp == 0 || i.Flags&net.FlagLoopback != 0 {
			continue
		}
		ln := strings.ToLower(i.Name)
		skip := false
		for _, v := range virtualNames {
			if strings.Contains(ln, v) {
				skip = true
			}
		}
		if skip {
			continue
		}
		as, _ := i.Addrs()
		for _, a := range as {
			ipn, ok := a.(*net.IPNet)
			if !ok || ipn.IP.To4() == nil || !ipn.IP.IsPrivate() {
				continue
			}
			r := 2
			switch {
			case ipn.IP[12] == 192:
				r = 0
			case ipn.IP[12] == 10:
				r = 1
			}
			cs = append(cs, c{ipn.IP.String(), r})
		}
	}
	sort.SliceStable(cs, func(a, b int) bool { return cs[a].rank < cs[b].rank })
	out := make([]string, 0, len(cs))
	for _, x := range cs {
		out = append(out, x.ip)
	}
	return out
}

// pcwatch://pair?h=ip1,ip2&p=8765&t=TOKEN&n=hostname
func pairLink() string {
	q := url.Values{}
	q.Set("h", strings.Join(pairHosts(), ","))
	q.Set("p", fmt.Sprint(cfg.Port))
	q.Set("t", cfg.Token)
	q.Set("n", hostName)
	q.Set("k", cfg.Key)
	return "pcwatch://pair?" + q.Encode()
}

func isLoopback(r *http.Request) bool {
	h, _, _ := net.SplitHostPort(r.RemoteAddr)
	ip := net.ParseIP(h)
	return ip != nil && ip.IsLoopback()
}

// The pairing page contains the token, so it is only served to this PC itself, never to the network.
func registerPair(mux *http.ServeMux) {
	mux.HandleFunc("/pair.png", func(w http.ResponseWriter, r *http.Request) {
		if !isLoopback(r) {
			http.NotFound(w, r)
			return
		}
		png, err := qrcode.Encode(pairLink(), qrcode.Medium, 560)
		if err != nil {
			http.Error(w, err.Error(), 500)
			return
		}
		w.Header().Set("Content-Type", "image/png")
		w.Header().Set("Cache-Control", "no-store")
		_, _ = w.Write(png)
	})
	mux.HandleFunc("/pair", func(w http.ResponseWriter, r *http.Request) {
		if !isLoopback(r) {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-store")
		hosts := strings.Join(pairHosts(), ", ")
		fmt.Fprintf(w, `<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<title>Pair PC Watch</title>
<style>body{font-family:system-ui,sans-serif;background:#0f172a;color:#e2e8f0;text-align:center;padding:24px}
img{background:#fff;padding:14px;border-radius:12px;max-width:min(80vw,420px)}code{background:#1e293b;padding:3px 8px;border-radius:6px;word-break:break-all}
.s{color:#94a3b8;max-width:520px;margin:12px auto}</style>
<h2>Pair your phone with %s</h2>
<img src="/pair.png" alt="pairing QR code">
<p class=s>Open <b>PC Watch</b> on your phone, tap <b>Scan QR</b> and point the camera at this code. Keep your phone on the same Wi-Fi.</p>
<p class=s>No camera? In the app's Settings paste this link instead:<br><br><code>%s</code></p>
<p class=s>Addresses: %s &middot; port %d &middot; token <code>%s</code><br>This page is only visible on this PC.</p>`,
			htmlEsc(hostName), htmlEsc(pairLink()), htmlEsc(hosts), cfg.Port, htmlEsc(cfg.Token))
	})
}

func htmlEsc(s string) string {
	return strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", `"`, "&quot;").Replace(s)
}

func openPairPage() {
	u := fmt.Sprintf("http://127.0.0.1:%d/pair", cfg.Port)
	switch runtime.GOOS {
	case "windows":
		_ = exec.Command("rundll32", "url.dll,FileProtocolHandler", u).Start()
	case "darwin":
		_ = exec.Command("open", u).Start()
	default:
		_ = exec.Command("xdg-open", u).Start()
	}
}
