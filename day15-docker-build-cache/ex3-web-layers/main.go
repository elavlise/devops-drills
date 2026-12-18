// web：一个最小的 Go Web 服务。
//
//	GET /healthz  -> "ok"（健康检查）
//	GET /         -> /srv/public 目录下的静态网页
package main

import (
	"log"
	"net/http"
	"time"
)

func main() {
	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", healthz)
	mux.Handle("/", http.FileServer(http.Dir("/srv/public")))

	srv := &http.Server{
		Addr:              ":8080",
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
	}
	log.Println("listening on :8080")
	log.Fatal(srv.ListenAndServe())
}
