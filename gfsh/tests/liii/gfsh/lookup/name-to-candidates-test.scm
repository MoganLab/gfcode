;; name->candidates
;; 生成命令名在 PATH 搜索中的候选文件名列表。
;;
;; 语法
;; ----
;; (name->candidates name)
;;
;; 参数
;; ----
;; name : string?
;; 命令名。
;;
;; 返回值
;; ----
;; (list-of string?)
;; 非 Windows 返回单元素列表 (name)。
;; Windows 上：name 已带 PATHEXT 扩展名时返回 (name)；
;; 否则返回 name 追加各 PATHEXT 扩展名后的候选列表（保持 PATHEXT 顺序）。
;; 不生成无扩展名候选——这是跳过同名 #!/bin/sh 脚本、优先 .cmd/.exe
;; 的关键。

(import (scheme base) (liii check) (liii os) (liii string) (liii gfsh lookup))

(check-set-mode! 'report-failed)

(when (not (os-windows?))
  (check (name->candidates "ls") => '("ls"))
) ;when

(when (os-windows?)
  ;; 裸名：追加所有 PATHEXT 扩展名，不生成无扩展名候选
  (let ((cands (name->candidates "scoop")) (exts (windows-pathext-list)))
    (check-true (and (list? cands) (= (length cands) (length exts))))
    ;; 每个候选都是 scoop + 某扩展名
    (for-each
      (lambda (c)
        (check-true
          (string=? (substring c 0 (min 5 (string-length c))) "scoop")
        ) ;check-true
      ) ;lambda
      cands
    ) ;for-each
    ;; 不含无扩展名 scoop 本身
    (check-true (not (member "scoop" cands)))
    ;; 含 scoop.cmd（PATHEXT 默认含 .cmd）
    (check-true (pair? (member "scoop.cmd" cands)))
  ) ;let

  ;; 已带 PATHEXT 扩展名：原样返回单元素
  (check (name->candidates "scoop.cmd") => '("scoop.cmd"))
  (check (name->candidates "git.exe") => '("git.exe"))
) ;when

(check-report)
