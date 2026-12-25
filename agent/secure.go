package main

// Encrypted, authenticated channel for everything that reads private data or changes the PC.
// The phone gets a 256-bit key from the pairing QR code; the key is never sent over the network.
//   request:  {n: nonce, t: unix seconds, d: ChaCha20(kEnc, n, json), m: HMAC(kMac, "req|n|t|d")}
//   response: {n: nonce, d: ChaCha20(kEnc, n, json), m: HMAC(kMac, "res|reqNonce|n|d")}
// Nonces are remembered and timestamps must be fresh, so a captured request cannot be sent again.

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"io"
	"net/http"
	"strconv"
	"sync"
	"time"

	"golang.org/x/crypto/chacha20"
)

const clockSlack = 90 // seconds

var (
	startedAt = time.Now().Unix()
	nonceMu   sync.Mutex
	nonces    = map[string]int64{}
)

func randHex(n int) string {
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return hex.EncodeToString(b)
}

func derive(label string) []byte {
	k, _ := hex.DecodeString(cfg.Key)
	h := hmac.New(sha256.New, k)
	h.Write([]byte(label))
	return h.Sum(nil)
}

func mac(msg string) string {
	h := hmac.New(sha256.New, derive("mac"))
	h.Write([]byte(msg))
	return hex.EncodeToString(h.Sum(nil))
}

func crypt(nonceHex string, data []byte) ([]byte, error) {
	n, err := hex.DecodeString(nonceHex)
	if err != nil {
		return nil, err
	}
	c, err := chacha20.NewUnauthenticatedCipher(derive("enc"), n) // authenticated by the HMAC above
	if err != nil {
		return nil, err
	}
	out := make([]byte, len(data))
	c.XORKeyStream(out, data)
	return out, nil
}

type envelope struct {
	N string `json:"n"`
	T int64  `json:"t,omitempty"`
	D string `json:"d"`
	M string `json:"m"`
}

// openRequest checks an envelope and returns the plain JSON inside; code is an HTTP status when it fails.
func openRequest(e envelope, now int64) ([]byte, int) {
	if len(e.N) != 24 || !hmac.Equal([]byte(mac("req|"+e.N+"|"+strconv.FormatInt(e.T, 10)+"|"+e.D)), []byte(e.M)) {
		return nil, http.StatusUnauthorized
	}
	// startedAt: the nonce memory is empty after a restart, so refuse anything signed before it
	if e.T < now-clockSlack || e.T > now+clockSlack || e.T < startedAt-2 {
		return nil, http.StatusConflict // the phone corrects its clock offset and retries
	}
	nonceMu.Lock()
	for n, t := range nonces {
		if t < now-2*clockSlack {
			delete(nonces, n)
		}
	}
	_, seen := nonces[e.N]
	nonces[e.N] = now
	nonceMu.Unlock()
	if seen {
		return nil, http.StatusUnauthorized
	}
	raw, err := base64.StdEncoding.DecodeString(e.D)
	if err != nil {
		return nil, http.StatusBadRequest
	}
	plain, err := crypt(e.N, raw)
	if err != nil {
		return nil, http.StatusBadRequest
	}
	return plain, http.StatusOK
}

func sealResponse(reqNonce string, v any) envelope {
	plain, _ := json.Marshal(v)
	n := randHex(12)
	ct, _ := crypt(n, plain)
	d := base64.StdEncoding.EncodeToString(ct)
	return envelope{N: n, D: d, M: mac("res|" + reqNonce + "|" + n + "|" + d)}
}

func secureHandler(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	if r.Method != http.MethodPost {
		http.Error(w, "POST only", http.StatusMethodNotAllowed)
		return
	}
	var e envelope
	if err := json.NewDecoder(io.LimitReader(r.Body, 16<<10)).Decode(&e); err != nil {
		http.Error(w, "bad request", http.StatusBadRequest)
		return
	}
	now := time.Now().Unix()
	plain, code := openRequest(e, now)
	if code == http.StatusConflict {
		w.WriteHeader(code)
		_ = json.NewEncoder(w).Encode(map[string]int64{"now": now})
		return
	}
	if code != http.StatusOK {
		time.Sleep(300 * time.Millisecond)
		http.Error(w, "unauthorized", code)
		return
	}
	var req request
	if err := json.Unmarshal(plain, &req); err != nil {
		http.Error(w, "bad request", http.StatusBadRequest)
		return
	}
	_ = json.NewEncoder(w).Encode(sealResponse(e.N, dispatch(req)))
}
