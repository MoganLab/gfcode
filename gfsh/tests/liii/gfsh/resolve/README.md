# (liii gfsh resolve) 命令头解析

负责 Windows 上对裸名 `find`/`find.exe` 命令头的拦截与解析，避免误解析到
`C:\Windows\System32\find.exe`（文本过滤工具，语义与 GNU/uutils find 完全
不同）。gfsh 是 gfcode 专用的 bash 子集，命令语义以 GNU/coreutils 为准，
`find` 在 gfsh 内永远指 GNU/uutils find。

使用时导入：

```scheme
(import (liii gfsh resolve))
```

## 常见用法示例

```scheme
;; 示例1：解析命令头（gfsh 内部调用）
(sh-resolve-command-head "find")
;; => "C:\\Users\\<user>\\scoop\\shims\\find.exe"（命中）
;; 缺失时抛 environment-error，含 scoop 安装指引

;; 示例2：查询解析路径（type/which 用，不抛异常）
(sh-lookup-find-path)
;; => 命中返回路径，落空返回 #f
```

## 设计要点

- 仅 Windows 生效，非 Windows 平台所有函数原样放行，不探测、不注册。
- lazy：首次执行 `find` 时才探测，命中后 `(run-set! 'find <path>)` 缓存。
- 失败不缓存：用户中途 `scoop install` 后无需重启会话。
- 显式全路径（含 System32 路径）不拦截，尊重调用者意图。

## 函数分类索引

### 一、执行路径

- `sh-resolve-command-head` - 解析命令头，命中缓存到注册表，落空抛 environment-error

### 二、查询路径

- `sh-lookup-find-path` - 查询 find 解析路径，供 type/which 使用（不抛异常）

### 三、辅助

- `sh-find-command-name?` - 判断是否为需拦截的裸名 find/find.exe
- `sh-find-resolution-message` - 缺失时的统一报错文案（含安装指引）
