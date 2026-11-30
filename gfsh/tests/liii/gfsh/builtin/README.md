# (liii gfsh builtin) 内建命令模块

负责 gfsh 内建命令（cd、echo 等）的求值与重定向支持，
与 eval 模块的子进程调度职责分离。

使用时导入：

```scheme
(import (liii gfsh builtin))
```

## 常见用法示例

```scheme
;; 示例1：内建 cd（失败返回退出码 1，不抛错）
(eval-cd '("/tmp"))          ; => 0
(eval-cd '("no_such_dir"))   ; => 1，stderr 输出可读信息

;; 示例2：内建 echo
(eval-echo '("hello" "world"))   ; 输出 "hello world\n"，返回 0

;; 示例3：内建 type 查询命令类型
(eval-type '("cd"))              ; 输出 "cd is a shell builtin\n"，返回 0
(eval-type '("-t" "for"))        ; 输出 "keyword\n"，返回 0
(eval-type '("-p" "ls"))         ; 输出文件路径，返回 0

;; 示例4：带重定向执行内建命令
(eval-builtin-with-opts
  (lambda () (eval-echo '("hi")))
  (list :stdout "out.txt"))      ; 输出写入 out.txt
```

## 函数分类索引

### 一、内建命令

- `eval-cd` - 切换工作目录，失败返回 1
- `eval-echo` - 参数以空格连接输出并换行
- `eval-type` - 显示命令的类型与执行路径信息

### 二、重定向与错误输出

- `eval-builtin-with-opts` - 按 :stdout/:stdout-mode 重定向执行内建命令
- `sh-error-display` - 向宿主 stderr（*stderr*）输出错误信息
