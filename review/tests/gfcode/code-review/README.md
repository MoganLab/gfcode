# code-review 模块单元测试

本目录测试 `review/gfcode/code-review/` 下的代码审查扩展库：

- `model/`：交互式 `/review` 默认模型选择（`all-in-one/best`）与模型生命周期 hooks
- `interactive/`：`/review` 命令参数转换、fallback 降级与请求构造
- `review-model-flow-test.scm`：端到端验证 review 默认使用 `best`、运行中手动换模、fallback/中止/异常退出后恢复原模型
- 其余子目录：变更收集、提示词、响应解析、预览、策略叠加层与自动审查注入测试

运行命令：

```bash
gf test review/tests/gfcode/code-review/
```
