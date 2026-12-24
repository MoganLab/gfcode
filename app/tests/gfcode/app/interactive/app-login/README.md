# (gfcode app interactive app-login) 模块函数索引

`(gfcode app interactive app-login)` 提供 `/login` 交互式命令的调度、选择器与对话框状态流转以及凭证持久化。

使用时导入：

```scheme
(import (gfcode app interactive app-login))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-app-submit-login!
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- go worker 会话只能看到导出绑定：worker 调用链上的助手须导出
- \---------- OAuth 设备码登录（kimi-coding 订阅） ----------
- 启动占位组件：设备授权请求在后台 worker 中发出，device\_code 事件
- 到达后替换为真正的 login-device-code 组件。go 只能传可序列化数据
- （app record 含闭包不可传），取消信号经独立 cancel-chan 传递
- device\_code 事件：(kimi\_oauth\_device\_code provider user-code uri interval expires)
- 用真实 user\_code/URL 替换占位组件
- done 事件：成功落盘 + reload\_models + 上屏；失败上屏错误卡片；
- 用户取消（kimi-oauth-cancelled）静默收尾
