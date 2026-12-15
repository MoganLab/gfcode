# (gfcode guard walker)：sh-stem 纯遍历器

本模块把 sh-stem AST 转成策略引擎使用的命令调用列表。它只检查 AST 结构：不执行命令替换、不读取环境变量、不切换目录、不创建子进程、不写文件。

## 1\. sh-guard-walk

```scheme
(sh-guard-walk ast) ; => invocation 列表
```

`ast` 通常来自 `(liii gfsh parser)` 的 `bash->sh-stem`。每个 invocation 是关联列表：

| 键                 | 类型   | 含义                                                        |
| ------------------ | ------ | ----------------------------------------------------------- |
| `tool`             | 字符串 | 固定为 `"bash"`；供规则的 `tool` 维度匹配。                 |
| `command`          | 字符串 | 静态命令名，尚未做路径/大小写规范化。                       |
| `args`             | 列表   | 参数顺序；静态参数为字符串，动态参数位置为 `#f`。           |
| `dynamic-command?` | 布尔值 | 成功返回时固定为 `#f`；动态命令名会直接分析失败。           |
| `dynamic-args?`    | 布尔值 | 任一参数是否含变量、波浪号、命令替换或动态拼接。            |
| `write-target`     | `#f`   | bash 调用恒为 `#f`；`pathPrefix` 规则因此不匹配 bash 调用。 |

示例：

```scheme
(sh-guard-walk (bash->sh-stem "git status"))
;; => (((tool . "bash")
;;      (command . "git")
;;      (args "status")
;;      (dynamic-command? . #f)
;;      (dynamic-args? . #f)
;;      (write-target . #f)))

(sh-guard-walk (bash->sh-stem "echo $VALUE"))
;; args 为 (#f)，dynamic-args? 为 #t
```

## 2\. AST 覆盖

| 节点                                     | 行为                                                                       |
| ---------------------------------------- | -------------------------------------------------------------------------- |
| 普通命令                                 | 产生一个 invocation。                                                      |
| `sh-and`、`sh-or`、`sh-seq`、`sh-pipe`   | 遍历全部分支，不根据短路语义跳过命令。                                     |
| `sh-if`                                  | 检查条件、then、else 三部分。                                              |
| `sh-while`                               | 检查循环条件及循环体中的命令（不支持执行，仅静态分析）。                   |
| `sh-case`                                | 检查待匹配词、各分支模式中的动态词及分支体命令（不支持执行，仅静态分析）。 |
| `sh-not`、`sh-bg`                        | 检查内部命令。                                                             |
| `gfsh`、`sh-group`                       | 检查子 shell/分组中的全部命令。                                            |
| `sh-for`                                 | 检查循环列表中的动态词及循环体。                                           |
| `sh-set`                                 | 检查值中的动态词/命令替换，不修改环境。                                    |
| `sh-out`、`sh-append`、`sh-err`、`sh-in` | 检查目标中的动态词及被包裹命令。                                           |
| `sh-cmd`                                 | 递归分析替换内命令，但不执行替换。                                         |
| `sh-ref`、`sh-tilde`、`sh-concat`        | 标记动态性。                                                               |
| `sh-heredoc`                             | 作为数据处理，不把正文当成命令。                                           |
| `noop`                                   | 返回空调用列表。                                                           |
| `env`                                    | 跳过赋值和已支持的包装选项，分析实际内部命令。                             |

重定向目标当前只检查其中的命令替换，不生成文件访问意图；路径规则属于后续 PR 3。

## 3\. 安全失败

动态命令名、非法节点、非法动态词、损坏的循环/重定向结构以及未支持的 `env` 选项抛 `sh-guard-analysis-error`。调用方应把它转成 block，而不是猜测命令含义后放行。
