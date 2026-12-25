package main

import (
	"fmt"
	"log"
	"net/http"
	"os"
)

// version diisi saat build lewat: -ldflags "-X main.version=v2"
var version = "dev"

// instance menunjukkan "siapa" yang menjawab request:
// - Cloud Run mengisi K_REVISION (nama revision)
// - ECS Fargate: hostname container (unik per task)
func instance() string {
	if r := os.Getenv("K_REVISION"); r != "" {
		return r
	}
	if h, err := os.Hostname(); err == nil {
		return h
	}
	return "unknown"
}

func newMux() *http.ServeMux {
	mux := http.NewServeMux()

	// Dipakai load balancer / platform untuk health check.
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, _ *http.Request) {
		fmt.Fprintln(w, "ok")
	})

	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		fmt.Fprintf(w, "Hello from CI/CD demo | version=%s | instance=%s\n", version, instance())
	})
	return mux
}

func main() {
	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}
	log.Printf("starting version=%s on :%s", version, port)
	log.Fatal(http.ListenAndServe(":"+port, newMux()))
}
