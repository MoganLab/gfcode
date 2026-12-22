# (gfcode code-review auto-fix) 模块函数索引

`(gfcode code-review auto-fix)` 提供自动修复高优问题的筛选、轮次上限常量与说明文本。

## 函数分类索引

- `PI_REVIEW_MAX_AUTO_FIXES`：固定上限 5，表示最多 5 次 fix、最多 6 次 review（第 6 次为最后一次修复后的复审）。
- `pi-review-auto-selection`：按严重程度排序后筛选 `CRITICAL` 与 `HIGH`，保留编号；无匹配或含 `parse-error` 时返回 `#f`。
- `pi-review-auto-limit-notice`：生成达到修复上限后的提示文本。
