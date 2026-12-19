// Gateway proxy for Sonarr on FygoOS.
//
// Sonarr only listens on TCP, and the FygoOS gateway needs a Unix socket. This
// proxy listens on the socket and forwards to Sonarr on 127.0.0.1. It also opens
// the TCP port from the settings file (localhost only, or all addresses when
// external access is on), so Sonarr itself never listens outside localhost. The
// settings file is re-read every 5 seconds.
//
// Sonarr runs with UrlBase = prefix. Requests that arrive without the prefix
// (external port, or a gateway that strips it) get it added.
package main

import (
	"bytes"
	"context"
	"io"
	"flag"
	"log"
	"net"
	"net/http"
	"net/http/httputil"
	"net/url"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"syscall"
	"time"
)

var (
	sockPath = flag.String("socket", "app.sock", "Unix socket for the FygoOS gateway")
	prefix   = flag.String("prefix", "/app/sonarr", "gateway path prefix, also Sonarr's UrlBase")
	target   = flag.String("target", "127.0.0.1:48989", "Sonarr address")
	settings = flag.String("settings", "settings", "settings file (port_access=, port=)")
)

// themeScript makes Sonarr's "Auto" theme follow the FygoOS theme when Sonarr
// runs in a FygoOS window. FygoOS sets theme-mode="dark" on its <body>; the
// gateway makes the window same-origin, so we can read and watch it. The
// script replaces the "(prefers-color-scheme: dark)" media query with one
// driven by that attribute.
// Outside FygoOS (external port) it does nothing.
const themeScript = `(function () {
  var body;
  try { if (window.parent !== window) body = window.parent.document.body; } catch (e) {}
  if (!body) return;
  var QUERY = "(prefers-color-scheme: dark)";
  var listeners = [];
  var mql = {
    media: QUERY,
    onchange: null,
    get matches() { return body.getAttribute("theme-mode") === "dark"; },
    addEventListener: function (t, f) { if (t === "change") listeners.push(f); },
    removeEventListener: function (t, f) { listeners = listeners.filter(function (g) { return g !== f; }); },
    addListener: function (f) { listeners.push(f); },
    removeListener: function (f) { listeners = listeners.filter(function (g) { return g !== f; }); },
    dispatchEvent: function () { return true; }
  };
  var native = window.matchMedia.bind(window);
  window.matchMedia = function (q) {
    return q.replace(/\s+/g, " ").trim() === QUERY ? mql : native(q);
  };
  var last = mql.matches;
  new MutationObserver(function () {
    var now = mql.matches;
    if (now === last) return;
    last = now;
    var ev = { matches: now, media: QUERY };
    listeners.slice().forEach(function (f) { f(ev); });
    if (typeof mql.onchange === "function") mql.onchange(ev);
  }).observe(body, { attributes: true, attributeFilter: ["theme-mode"] });
})();
`

func handler() http.Handler {
	base := strings.TrimSuffix(*prefix, "/")
	scriptPath := base + "/__fygoos/theme.js"
	tag := []byte(`<script src="` + scriptPath + `"></script>`)

	proxy := httputil.NewSingleHostReverseProxy(&url.URL{Scheme: "http", Host: *target})
	proxy.FlushInterval = -1 // stream live updates
	proxy.ErrorHandler = func(w http.ResponseWriter, r *http.Request, err error) {
		http.Error(w, "Sonarr is starting, try again in a few seconds.", http.StatusBadGateway)
	}
	// Load the theme script first in every HTML page, before Sonarr's own code.
	proxy.ModifyResponse = func(resp *http.Response) error {
		if !strings.HasPrefix(resp.Header.Get("Content-Type"), "text/html") || resp.Header.Get("Content-Encoding") != "" {
			return nil
		}
		b, err := io.ReadAll(resp.Body)
		resp.Body.Close()
		if err != nil {
			return err
		}
		if i := bytes.Index(bytes.ToLower(b), []byte("<head>")); i >= 0 {
			i += len("<head>")
			b = append(b[:i:i], append(tag, b[i:]...)...)
		}
		resp.Body = io.NopCloser(bytes.NewReader(b))
		resp.ContentLength = int64(len(b))
		resp.Header.Set("Content-Length", strconv.Itoa(len(b)))
		return nil
	}

	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != base && !strings.HasPrefix(r.URL.Path, base+"/") {
			r.URL.Path = base + r.URL.Path
			r.URL.RawPath = ""
		}
		if r.URL.Path == scriptPath {
			w.Header().Set("Content-Type", "text/javascript; charset=utf-8")
			w.Header().Set("Cache-Control", "no-cache")
			io.WriteString(w, themeScript)
			return
		}
		// Get HTML uncompressed so the script tag can be added.
		if strings.Contains(r.Header.Get("Accept"), "text/html") {
			r.Header.Del("Accept-Encoding")
		}
		proxy.ServeHTTP(w, r)
	})
}

// wantedAddr returns the TCP address to listen on: the port on 127.0.0.1 so
// other apps on the NAS can use Sonarr's API, or on all addresses when external
// access is on. Empty when no valid port is set.
func wantedAddr() string {
	b, _ := os.ReadFile(*settings)
	on, port := false, 0
	for _, l := range strings.Split(string(b), "\n") {
		k, v, _ := strings.Cut(strings.TrimSpace(l), "=")
		switch k {
		case "port_access":
			on = v == "true"
		case "port":
			port, _ = strconv.Atoi(v)
		}
	}
	if port < 1024 || port > 65535 {
		return ""
	}
	if on {
		return ":" + strconv.Itoa(port)
	}
	return "127.0.0.1:" + strconv.Itoa(port)
}

func main() {
	flag.Parse()
	h := handler()

	os.Remove(*sockPath)
	ul, err := net.Listen("unix", *sockPath)
	if err != nil {
		log.Fatal(err)
	}
	os.Chmod(*sockPath, 0666)
	go http.Serve(ul, h)
	log.Printf("listening on %s, forwarding to %s", *sockPath, *target)

	var tcp *http.Server
	current, failed := "", ""
	sync := func() {
		want := wantedAddr()
		if want == current {
			return
		}
		if tcp != nil {
			tcp.Shutdown(context.Background())
			log.Printf("closed %s", current)
			tcp, current = nil, ""
		}
		if want == "" {
			return
		}
		ln, err := net.Listen("tcp", want)
		if err != nil {
			if failed != want {
				log.Printf("cannot listen on %s: %v (retrying every 5 s)", want, err)
				failed = want
			}
			return
		}
		failed = ""
		tcp, current = &http.Server{Handler: h}, want
		go tcp.Serve(ln)
		log.Printf("listening on %s", want)
	}
	sync()

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGTERM, syscall.SIGINT)
	tick := time.NewTicker(5 * time.Second)
	for {
		select {
		case <-tick.C:
			sync()
		case <-sig:
			ul.Close()
			os.Remove(*sockPath)
			return
		}
	}
}
