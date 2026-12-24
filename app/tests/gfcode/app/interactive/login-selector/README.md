# (gfcode app interactive login-selector) 模块函数索引

`(gfcode app interactive login-selector)` 提供登录服务商选择器组件（Login Selector），支持展示服务商列表、配置状态与模糊搜索。

使用时导入：

```scheme
(import (gfcode app interactive login-selector))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc make-login-selector
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 非 #f 时处于二级登录方式选择态，值为目标 provider
- 二级登录方式选择：登记了订阅 OAuth 的 provider 展示
- 「API Key / Kimi Code 订阅（OAuth）」两项（1402 §5.4）
- 预选末项时也完整显示默认供应商列表。
- 仅调整 /login 的默认展示顺序，保留调用方传入的列表。
- 未注入二级回调时退化：两种方式都走 on-select（旧行为可用）
