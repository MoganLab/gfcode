# (gfcode app config overlay) 模块函数分类索引

`(gfcode app config overlay)` 提供配置视图只读覆盖层的渲染与按键处理能力。

使用时导入：

```scheme
(import (gfcode app config overlay))
```

## 查看函数文档

```bash
gf doc pi-config-render-overlay
gf doc pi-config-overlay-step
```

## 函数分类索引

### 只读覆盖层

- `pi-config-render-overlay` - 渲染配置文件的只读覆盖层
- `pi-config-overlay-step` - 处理只读覆盖层上的按键

## 补充说明（源码注释迁移）

- \---------- 文本工具 ----------
- 安全窗口：从 offset 起取至多 rows 行（take 在长度不足时会报错）
- \---------- 尺寸 ----------
- \---------- 内容 ----------
- 虚拟条目（无文件）：说明有效值来自内置目录/注册表
- \---------- 主渲染 ----------
- 居中覆盖层：恰好 height 行，每行不超过 width
- offset 为垂直滚动行数，message 显示在底部提示行
- 框体 = 顶边 + 内容行 + 底边 + 提示行
- \---------- 键盘交互 ----------
- 返回 (list 新view 新offset)；按 q/escape/ctrl-c 返回 (list #f 0)
