;; parse-git
;; 静态解析 git 参数：剥离全局选项并定位子命令。
;;
;; 语法
;; ----
;; (parse-git argv)
;;
;; 参数
;; ----
;; argv : list?
;; 已静态展开的参数列表，动态参数以 #f 占位。
;;
;; 返回值
;; ----
;; 关联列表，含 c-dirs、git-dir-arg、work-tree-arg、subcommand、args 五个键。

(import (scheme base) (liii check) (gfcode guard command git))
(check-set-mode! 'report-failed)

(define (ref parsed key)
  (cdr (assq key parsed))
) ;define

;; 普通子命令：无全局选项。
(let ((p (parse-git '("status"))))
  (check (ref p 'c-dirs) => '())
  (check (ref p 'git-dir-arg) => #f)
  (check (ref p 'work-tree-arg) => #f)
  (check (ref p 'subcommand) => "status")
  (check (ref p 'args) => '())
) ;let

;; 子命令带参数。
(let ((p (parse-git '("commit" "-m" "msg"))))
  (check (ref p 'subcommand) => "commit")
  (check (ref p 'args) => '("-m" "msg"))
) ;let

;; -C <path> 消费后续参数，记录到 c-dirs。
(let ((p (parse-git '("-C" "../repo" "status"))))
  (check (ref p 'c-dirs) => '("../repo"))
  (check (ref p 'subcommand) => "status")
  (check (ref p 'args) => '())
) ;let

;; -C<path> 粘连形式同样识别。
(let ((p (parse-git '("-C../repo" "status"))))
  (check (ref p 'c-dirs) => '("../repo"))
  (check (ref p 'subcommand) => "status")
) ;let

;; 连续 -C 累计到 c-dirs。
(let ((p (parse-git '("-C" ".." "-C" "child" "switch" "main"))))
  (check (ref p 'c-dirs) => '(".." "child"))
  (check (ref p 'subcommand) => "switch")
  (check (ref p 'args) => '("main"))
) ;let

;; -c <name>=<value> 消费后续参数但不计入 c-dirs。
(let ((p (parse-git '("-c" "color.ui=false" "status"))))
  (check (ref p 'c-dirs) => '())
  (check (ref p 'subcommand) => "status")
) ;let

;; -c<name>=<value> 粘连形式同样识别（取值不进 c-dirs）。
(let ((p (parse-git '("-ccolor.ui=false" "status"))))
  (check (ref p 'c-dirs) => '())
  (check (ref p 'subcommand) => "status")
) ;let

;; --git-dir=<path> 记录到 git-dir-arg。
(let ((p (parse-git '("--git-dir=/repo/.git" "status"))))
  (check (ref p 'git-dir-arg) => "/repo/.git")
  (check (ref p 'c-dirs) => '())
  (check (ref p 'subcommand) => "status")
) ;let

;; --git-dir <path> 分离取值记录到 git-dir-arg。
(let ((p (parse-git '("--git-dir" "/repo/.git" "status"))))
  (check (ref p 'git-dir-arg) => "/repo/.git")
  (check (ref p 'subcommand) => "status")
) ;let

;; --work-tree=<path> 记录到 work-tree-arg。
(let ((p (parse-git '("--work-tree=/repo" "status"))))
  (check (ref p 'work-tree-arg) => "/repo")
  (check (ref p 'c-dirs) => '())
) ;let

;; 不消费后续参数的全局开关。
(let ((p (parse-git '("--no-pager" "log"))))
  (check (ref p 'c-dirs) => '())
  (check (ref p 'subcommand) => "log")
) ;let

(let ((p (parse-git '("--no-replace-objects" "status"))))
  (check (ref p 'subcommand) => "status")
) ;let

;; 全局选项与子命令参数混合：args 只含子命令之后的参数。
(let ((p (parse-git '("-C" "repo" "switch" "-c" "feature"))))
  (check (ref p 'c-dirs) => '("repo"))
  (check (ref p 'subcommand) => "switch")
  (check (ref p 'args) => '("-c" "feature"))
) ;let

;; -- 之后全为子命令参数（首个非 -- 词为子命令）。
(let ((p (parse-git '("--" "status"))))
  (check (ref p 'c-dirs) => '())
  (check (ref p 'subcommand) => "status")
  (check (ref p 'args) => '())
) ;let

(let ((p (parse-git '("-C" "repo" "--" "switch" "main"))))
  (check (ref p 'c-dirs) => '("repo"))
  (check (ref p 'subcommand) => "switch")
  (check (ref p 'args) => '("main"))
) ;let

;; 取值选项缺失取值：-C 为末参数，子命令不可定。
(let ((p (parse-git '("-C"))))
  (check (ref p 'c-dirs) => '(#f))
  (check (ref p 'subcommand) => #f)
) ;let

;; -C 取值动态：记录 #f，后续仍可继续定位子命令。
(let ((p (parse-git '("-C" #f "status"))))
  (check (ref p 'c-dirs) => '(#f))
  (check (ref p 'subcommand) => "status")
) ;let

;; 子命令动态：subcommand 为 #f。
(let ((p (parse-git '(#f "main"))))
  (check (ref p 'subcommand) => #f)
  (check (ref p 'args) => '("main"))
) ;let

;; 子命令参数动态：args 保留 #f 占位。
(let ((p (parse-git '("switch" #f))))
  (check (ref p 'subcommand) => "switch")
  (check (ref p 'args) => '(#f))
) ;let

;; 无参数：subcommand 为 #f。
(let ((p (parse-git '())))
  (check (ref p 'c-dirs) => '())
  (check (ref p 'subcommand) => #f)
  (check (ref p 'args) => '())
) ;let

;; -C 取值含空格的路径（walker 已去引号，按字面路径记录）。
(let ((p (parse-git '("-C" "../my repo" "status"))))
  (check (ref p 'c-dirs) => '("../my repo"))
  (check (ref p 'subcommand) => "status")
) ;let

;; --git-dir 与 --work-tree 同时指定。
(let ((p (parse-git '("--git-dir" "/r/.git" "--work-tree" "/r" "status"))))
  (check (ref p 'git-dir-arg) => "/r/.git")
  (check (ref p 'work-tree-arg) => "/r")
  (check (ref p 'subcommand) => "status")
) ;let

(check-report)
