# (gfcode app interactive footer) 模块函数索引

`(gfcode app interactive footer)` 提供交互模式底部状态栏组件（Footer）。

使用时导入：

```scheme
(import (gfcode app interactive footer))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

### 组件构建与类型判定

- `make-pi-footer` - 创建底部状态栏组件
- `pi-footer?` - 判断是否为底部状态栏组件

### 状态读取与设置

- `format-cwd-for-footer` - 格式化工作目录显示
- `pi-footer-branch` - 获取当前显示分支名
- `pi-footer-set-branch!` - 设置分支名
- `pi-footer-set-session-name!` - 设置会话名称
- `pi-footer-set-model!` - 设置模型与供应商
- `pi-footer-set-model-override!` - 设置临时模型标签，清除时恢复最新普通选择
- `pi-footer-set-thinking-level!` - 设置思考等级
- `pi-footer-message` - 获取临时提示消息
- `pi-footer-set-message!` - 设置临时提示消息
- `pi-footer-stats` - 获取当前设置的统计字符串
- `pi-footer-set-stats!` - 设置统计字符串
- `pi-footer-set-token-stats!` - 根据累计 Token、最新命中率与上下文占用设置统计行（含 CHxx.x% 与 x.x%/1.0M）
- `pi-footer-set-context-unknown!` - 上下文重建（压缩）后将占比置为未知（显示 "?"）
- `pi-footer-context-window` - 获取当前上下文窗口容量（Token 数）

## 补充说明（源码注释迁移）

- 用户主目录：复用 (liii path) 的 path-home（含 Windows HOMEDRIVE+HOMEPATH 回退），
- 未设置时返回 #f
- 页脚配色（24-bit RGB）
- 上色
- 上下文占用占比阈值（对齐上游 pi 页脚：\>90% 报错色、\>70% 警告色）
- 上下文描述上色：超阈值标红/标黄，其余按常规暗色显示
- 上下文占用：描述串（如 "12.3%/1.0M (auto)"）、占比（着色用）与窗口容量
- all-in-one 伪模型当前实际执行节点（provider . model . thinking-level）
- 页脚左下角统计行：token 统计 + 上下文占用描述
- 上下文段按占比阈值着色，其余部分保持暗色（对齐上游 pi 页脚）
- 显式给定整串统计时不再追加上下文描述
- 读取 footer 当前显示的分支名（#f 表示无分支）
- 分支切换检测联动：更新左下角分支显示（与 set-thinking-level! 同风格）
- /model 会话内切换模型后同步 footer 右下角：provider/model 与 supports 联动，并重置 active-node；可选同步 context-window
- 会话内切换 thinking level 后同步 footer 右下角标签。
- 切换瞬间直接显示用户所选等级；下一次请求回报 active\_node 时
- 替换为该节点按真实能力收敛后的实际生效值。
- all-in-one 交接后同步当前实际节点；同时更新上下文窗口容量
- 左下角统计串：token 统计与上下文描述的合并结果
- 整串统计覆盖：同时清空上下文描述（由调用方自行拼接）
- 更新 token 统计与上下文占用：
- context 可为 pi-context-usage record（页脚负责格式化与着色）、
- 字符串（直接作为描述，不着色）或 #f（沿用当前描述）
- 上下文重建（压缩）后占比未知：显示 "?"，窗口沿用最近一次已知值
- 当前上下文窗口容量（Token 数）
