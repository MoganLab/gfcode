# (liii gfsh lookup) Windows 命令解析共享层

提供 Windows 上 PATH + PATHEXT 命令查找逻辑，同时供 `type`（查询命令
类型）与 `resolve`（执行路径解析命令头）复用，避免两处重复实现且行为
分叉。无循环依赖：本库不依赖任何其它 gfsh 模块。

使用时导入：

```scheme
(import (liii gfsh lookup))
```

## 设计要点

- Windows 裸名命令经 `name->candidates` 只生成 PATHEXT 候选
  （`.com`/`.exe`/`.bat`/`.cmd` ...），**不生成无扩展名候选**。
- 这使得 shims 目录同时存在无扩展名 `#!/bin/sh` 脚本（如 scoop）与
  同名 `.cmd` 时，查找天然命中可执行的 `.cmd`，跳过不能直接
  `CreateProcess` 的 sh 脚本——这是 resolve 复用本层修复 scoop 裸名
  执行失败的根因点。

## 常见用法示例

```scheme
;; 示例1：生成命令候选名（不含无扩展名）
(name->candidates "scoop")
;; => ("scoop.com" "scoop.exe" "scoop.bat" "scoop.cmd" ...)

;; 示例2：沿 PATH 查找命令
(find-executables-in-path "scoop" #f)
;; => ("C:\\Users\\<user>\\scoop\\shims\\scoop.cmd")（命中首个目录）

;; 示例3：判断路径是否含目录
(path-with-dir? "C:\\Windows\\System32\\cmd.exe") ; => #t
(path-with-dir? "scoop")                          ; => #f
```

## 函数分类索引

### 一、候选与可执行性

- `name->candidates` - 生成命令名的 PATHEXT 候选列表（不含无扩展名）
- `windows-pathext-list` - 读取 PATHEXT 为小写扩展名列表
- `file-executable?` - 判断路径是否可执行（Windows 认 PATHEXT 后缀）

### 二、PATH 查找

- `find-direct-executable` - 对含路径的命令名按 PATHEXT 候选查找
- `find-dir-executables` - 在单个目录内按候选列表查找
- `find-executables-in-path` - 沿 PATH 搜索命令名
- `get-path-dirs` - 读取并拆分 PATH 为目录列表

### 三、辅助

- `join-dir-file` - 按平台分隔符拼接目录与文件名
- `path-with-dir?` - 判断命令名是否含路径分隔符或盘符前缀
