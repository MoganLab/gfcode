# (gfcode app interactive headless-login) 模块函数索引

`gfcode-go-cn` 的无图形化 OAuth 表单通过私有通道接收授权链接、提交遮掩输入，不使用聊天编辑器。使用 `Ctrl+Y` 复制完整链接，`Tab` 切换回执、code 和 state，`Enter` 提交，`Esc` 取消。

```scheme
(import (gfcode app interactive headless-login))
```

- `make-headless-login`：构造一轮登录的表单与回调。
- `headless-login?`、`headless-login-id`：识别当前组件及登录轮次。
- `headless-login-ready!`、`headless-login-url`：接收并展示完整授权链接。
- `headless-login-cursor-position`：按当前宽度和活动输入框定位光标。
- `headless-login-invalid!`：清空本次输入和撤销记录，保留本轮链接供重试。
- `headless-login-close!`：清除输入、释放私有通道，忽略后续按键。

```bash
gf doc make-headless-login
gf test app/tests/gfcode/app/interactive/headless-login/
```
