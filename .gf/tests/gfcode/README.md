# (gfcode ...) 内置扩展单元测试

`tests/gfcode/` 验证 `.gf/gfcode/` 单文件内置扩展库导出 `extension` 工厂的加载与注册行为。
多文件扩展位于各 domain 的 `gfcode/<name>/index.scm`（如 `review/gfcode/code-review/`），
其单元测试随 domain 放在 `<domain>/tests/gfcode/<name>/index/`。

从仓库根目录运行：

```bash
gf test .gf/tests/gfcode
```

- `tps/extension-test.scm` - TPS 扩展：事件钩子、usage 累加、格式化输出与通知回退
- `orca-agent-status/extension-test.scm` - Orca 状态 hook 扩展：生命周期事件上报 Orca hook 端点
- `orca-titlebar/extension-test.scm` - Orca 标题扩展：会话状态映射到终端标题
- `orca-prefill/extension-test.scm` - Orca 预填扩展：会话启动注入初始编辑器文本

多文件扩展测试：

```bash
gf test review/tests/gfcode
gf test web-search/tests/gfcode
gf test question/tests/gfcode
```
