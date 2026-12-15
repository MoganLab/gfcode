# (liii gfsh escape) 转义哨兵模块

反斜杠转义产生的 `$` / `~` 在词文本中的内部表示（issue #242）：
lexer 用 U+0001/U+0002 哨兵标记「此字符来自转义」，parser 据此还原为
字面片段，展开层不再把 `\$` 当作变量/命令替换引用。

使用时导入：

```scheme
(import (liii gfsh escape))
```

## 常见用法示例

```scheme
;; 转义 $ → 哨兵；其余字符原样
(escape-literal #\$)   ; => "\x0001;"
(escape-literal #\;)   ; => ";"

;; 词文本片段还原为字面量
(restore-literal "a\x0001;b")  ; => "a$b"
```

## 函数分类索引

### 一、哨兵常量与判定

- `escaped-dollar` - 转义 `$` 的哨兵字符串（U+0001）
- `escaped-tilde` - 转义 `~` 的哨兵字符串（U+0002）
- `sentinel-char?` - 判定字符是否为转义哨兵

### 二、编码与还原

- `escape-literal` - 转义产生的字符 → 词文本片段（`$`/`~` 用哨兵保护）
- `restore-literal` - 词文本中的哨兵还原为字面字符
- `raw-control-piece` - 源文本原生控制字符的读词保护（避免与哨兵混淆）
