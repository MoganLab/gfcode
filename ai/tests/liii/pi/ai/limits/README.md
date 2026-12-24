# (liii pi ai limits) 模块函数索引

`(liii pi ai limits)` 提供 AI 服务商用量上限（quota / usage limit）的统一识别与错误提示拼装，委托各 provider 注册的配额判定函数识别是否达到周期额度上限。

使用时导入：

```scheme
(import (liii pi ai limits))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-detect-usage-limit
```

## 函数分类索引

### 额度耗尽检测与提示

- `pi-detect-usage-limit` - 识别响应体是否达到服务商用量上限
- `pi-usage-limit-error?` - 判断响应是否属于额度耗尽错误（真值形式）
- `pi-usage-limit-error-message` - 生成面向用户的额度耗尽提示文本
- `pi-usage-limit-kind` - 获取额度耗尽判定结果的窗口类型

## 分层约定与消息规范

- 分层约定：
  - 拿到 HTTP 状态码与响应 JSON 之后，**具体解析由各 provider 注册的函数完成**（见 `providers/<id>.scm` 的 `PI_*_QUOTA_ERROR`，经 `(liii pi ai providers registry)` 取用）。各家字段结构不同：智谱看 `error.code`、Kimi 看 `error.type`、MiniMax 看消息尾部业务码等。
  - 额度耗尽判定只走各 provider 的注册解析函数做结构化匹配，**额度判定自身不靠错误文案文本匹配**（错误文案会变、会被本地化）；上下文超长（context overflow）的识别由同模块单独函数处理，与额度耗尽区分。同样，只有在适配器仍持有原始结构化错误对象时才做分类，避免从展示文案反推错误类型。
  - 未注册处理函数的 provider 不做额度判定，仍按原有状态码走可重试逻辑。
  - 判定结果类型为 `<pi-quota-limit>`（`kind` / `code` / `message`，定义在 `(liii pi ai providers quota)`）；若 provider handler 返回了 `<pi-quota-limit>` 但 `message` 为空（`#f`），用 `"HTTP <status-code>"` 生成兜底 message（`status-code` 非数字时为 `"usage limit reached"`）。
- 面向用户的消息格式约定：`"<provider>: <服务商官方消息原文>"` —— 加 provider 前缀以便辨识来源，对官方原文不改写、不追加额外建议文案。
