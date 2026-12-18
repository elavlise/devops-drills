// greet：一个最小的 Go 命令行程序，打印问候语。
package main

import (
	"fmt"
	"os"
)

func main() {
	name := "DevOps"
	if len(os.Args) > 1 {
		name = os.Args[1]
	}
	fmt.Printf("Hello, %s!\n", name)
}
