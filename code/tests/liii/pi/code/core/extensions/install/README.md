# (liii pi code core extensions install) 模块函数分类索引

`(liii pi code core extensions install)` 提供扩展单文件的安装与卸载能力，包含扩展名规范校验、目标路径解析、安装与卸载。

使用时导入：

```scheme
(import (liii pi code core extensions install))
```

## 查看函数文档

```bash
gf doc pi-valid-extension-name?
gf doc pi-resolve-install-target
gf doc pi-install-extension
gf doc pi-uninstall-extension
gf doc pi-resolve-link-source
gf doc pi-link-extension
```

## 函数分类索引

### 一、扩展安装与卸载
- `pi-valid-extension-name?` - 判断扩展名是否符合命名规范
- `pi-resolve-install-target` - 解析扩展安装的目标文件路径
- `pi-install-extension` - 安装本地 .scm 单文件扩展到扩展目录
- `pi-uninstall-extension` - 从扩展目录卸载指定的扩展

### 二、扩展本地链接
- `pi-resolve-link-source` - 解析本地待链接的扩展源码目录
- `pi-link-extension` - 将本地扩展目录软链接到扩展目录


## 补充说明（源码注释迁移）

- 链接目标 = 安装目标去掉 `.scm` 后缀（单文件目标为 `<name>.scm`，链接目标为同名目录 `<name>`）。
- 解析本地扩展目录返回 `(cons name source-dir)`。优先级：包目录 `gfcode/<name>/index.scm` > 单文件 `<name>.scm`。严格解析扩展包源目录：只认 `gfcode/<name>/index.scm` 结构不 fallback 到单文件，返回 `(cons name src-dir-string)`，不符合包结构时返回 `#f`。
- 建目录链接：Windows 用 `mklink /J`（junction，免管理员/开发者模式），Unix 用 `ln -s`。Windows 必须用原生反斜杠路径：`mklink` 会把正斜杠路径段（如 `/Users`）误判为命令行开关。
- 把本地扩展目录链接到用户级 `~/.gf/gfcode/<name>` 或项目级 `{cwd}/.gf/gfcode/<name>`（`:local? #t`）供开发联调。返回链接目标路径字符串，目标已存在时报错。
- 递归拷贝目录树 src -> dst（src/dst 均为 path），逐层 mkdir，文件用 `path-copy`，不含符号链接穿透处理（扩展源码一般为普通文件）。
- 远程仓库 URL 判定：`http(s)://`、`git@host:path` 或 `*.git`。其余一律视为本地路径，避免与本地名为 `"foo.git"` 的目录冲突。浅克隆远程仓库到唯一临时目录返回克隆后目录路径字符串，失败时抛 `install-error`（含 git 诊断文本）。
- 安装多文件包扩展：src-path 指向已存在的包目录（含 `gfcode/<name>/index.scm`）。成功返回安装目标路径字符串。远程仓库浅克隆到临时目录后走包目录安装；单文件扩展源须为 `.scm` 文件；多文件包扩展源目录须含 `gfcode/<name>/index.scm`。
