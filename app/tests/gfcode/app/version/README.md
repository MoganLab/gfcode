# (gfcode app version) 测试导览

`(gfcode app version)` 提供 gfcode 自身版本号解析，帮助首行与 TUI 页眉共用。

版本取自实际加载的代码根（库体顶层缓存的 `%self-source-file` 向上最近的
`gfproject.json`），与当前工作目录、工具注册层（`tool_base_dir`）无关；
解析失败按既定顺序兜底，最终兜底为 Goldfish 的 `(version)`。

## 运行测试

```bash
gf test app/tests/gfcode/app/version/
```

## 测试文件索引

- `pi-version-test.scm` — `pi-version`：版本号取自被加载代码根
- `pi-version-from-root-test.scm` — `pi-version-from-root`：源码仓库根、安装布局根与各类缺损输入的兜底分支
- `pi-code-root-test.scm` — `pi-code-root`：代码根向上查找 gfproject.json，与版本号解析同源
