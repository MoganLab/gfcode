# (gfcode app interactive widget-render) 单元测试

测试 Widget 行渲染辅助模块 `(gfcode app interactive widget-render)`，提供按宽度
拆分、限高与截断的纯函数，供渲染层组合 dock 区域。

从仓库根目录运行：

```bash
gf test app/tests/gfcode/app/interactive/widget-render/
```

## 函数

- `widget-visible-lines`：单个 Widget 的原始行列表按宽度拆分内嵌换行并截断到
  显示宽度，再按 10 行上限限高，超出追加 `... (widget truncated)` 提示。
- `widgets-visible-lines`：多个 Widget 按顺序拼接，每个 Widget 独立限高。
- `flat-line-list`：把“单个字符串或字符串列表”展平为一维行列表。
- `%pi-scroll-hint-line`：未跟随末尾时在视口底部叠加的“跳到最新消息”提示行。
- `fit-status-lines`：状态栏按终端宽度裁剪：规划态放不下时隐藏末尾退出提示，Review 态放不下时优先隐藏末尾反向切换提示，保留模式名称与（自动模式的）轮次，末尾复位符补回；其他状态行原样返回。

## 补充说明（源码注释迁移）

- 把一个 Widget 的原始行列表按宽度拆分内嵌换行并截断到显示宽度，
- 再按 %pi-widget-max-lines 限高，超出追加截断提示。返回最终行列表。
- 多个 Widget 的全部可见行列表，按顺序拼接，每个 Widget 独立限高。
- 把“单个字符串或字符串列表”展平为一维行列表：字符串算一行，列表原样保留。
- 规划态状态栏窄屏裁剪：完整文案放不下时隐藏末尾退出提示，保留模式
- 名称与切换提示，末尾复位符补回，避免串染后续行；其他状态行原样返回。
- Review 状态栏窄屏裁剪：完整文案放不下时优先隐藏末尾反向切换提示，
- 保留模式名称与轮次；末尾复位符补回。仅识别带 %ansi-reset 尾的行。
- 未跟随末尾时，在视口底部叠加“跳到最新消息”提示行
- （对齐上游 tui-alt-screen.ts 的 scrollToEndIndicator）
