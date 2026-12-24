# (gfcode app interactive slash-command-menu) 模块函数索引

`(gfcode app interactive slash-command-menu)` 提供斜杠命令自动补全与下拉菜单组件。

使用时导入：

```scheme
(import (gfcode app interactive slash-command-menu))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 扩展命令可能以带或不带前导斜杠的别名注册（如 "/review" 与 "review"），
- 菜单按去斜杠后的规范名去重，内置命令优先；取首个见到的别名条目，
- 避免同一命令在菜单中重复出现。注册表未加载或为空时返回空列表。
- 仅在输入行（允许前导空白）以 / 开头且尚未输入命令参数时补全；
- 当 enable-skill-commands? 为 #t 时，混入已发现的 /skill:<name> 命令；
- 扩展命令（来自默认注册表）始终参与匹配，按去斜杠规范名去重，内置优先；
- 无匹配时返回 #f，因此 /tmp 等路径不会留下空菜单。
