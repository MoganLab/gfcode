# (liii pi ai template) 模块函数索引

`(liii pi ai template)` 提供配置项值中的环境变量查找与模板展开功能，支持 `$VAR`、`${VAR}` 语法以及 `$$` 转义。

使用时导入：

```scheme
(import (liii pi ai template))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-resolve-config-value
```

## 函数分类索引

### 模板插值与环境查找

- `pi-resolve-config-value` - 解析并插值字符串中的环境变量模板
- `lookup-env-var` - 查找自定义环境或系统环境变量的值

## 环境变量参数约定

- `lookup-env-var` 的 `custom-env` 参数是**裸 alist**：`'(("NAME" . "value") ...)`；缺省或传 `#f` 时读取当前进程环境变量。
  - 校验规则：当 `custom-env` 非 `#f` 时必须是合法 alist 结构，否则抛 `type-error`；命中的条目其值必须是字符串（`string?`），非字符串时抛 `value-error`。
- 上层配置解析入口（如 `pi-resolve-config-value`）的 `opt-env` 为可选 rest list，形如 `(env-alist)`（即外层多包一层列表）；取出其中的裸 alist 透传给 `lookup-env-var` 等下游函数。调用方不传时 `opt-env` 为 `'()`，回退读取进程环境（传 `#f`）。
