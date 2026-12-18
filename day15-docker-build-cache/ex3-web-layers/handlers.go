package main

import "net/http"

// healthz 是健康检查接口：负载均衡器 / Kubernetes 会定期请求它，返回 200 说明服务活着。
func healthz(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	_, _ = w.Write([]byte("ok\n"))
}
