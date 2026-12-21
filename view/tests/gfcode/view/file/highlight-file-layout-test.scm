;; highlight-file-layout
;; 用 highlight 将整段行高亮为 ANSI 字符串列表（逐行传递状态），并按终端宽度折行。无语法定义或高亮失败时回退纯文本。
;;
;; 语法
;; ----
;; (highlight-file-layout lines def theme)
;;
;; 参数
;; ----
;; lines : (list string ...)
;; 原文行列表。
;; def : definition? | #f
;; highlight 语法定义对象；#f 表示回退纯文本。
;; theme : theme?
;; 渲染主题。
;;
;; 返回值
;; ----
;; (width -> (list string ...))
;; 接受终端宽度、返回高亮并折行后行列表的过程。

(import (scheme base)
  (liii check)
  (liii string)
  (only (liii highlight definition) load-syntax-definition)
  (only (liii highlight theme) default-breeze-dark-theme)
  (gfcode view file)
) ;import
(check-set-mode! 'report-failed)

(let ((def (load-syntax-definition "scheme")) (th (default-breeze-dark-theme)))
  ;; 高亮行含 ANSI 转义序列。
  (let ((layout (highlight-file-layout '("(define x 1)") def th)))
    (check-true (string-contains? (car (layout 80)) "\x1b;["))
  ) ;let
) ;let

;; 无定义时回退纯文本，无 ANSI 颜色码。
(let ((layout (highlight-file-layout '("plain text") #f (default-breeze-dark-theme)))
     ) ;
  (check (car (layout 80)) => "plain text")
  (check-false (string-contains? (car (layout 80)) "\x1b;["))
) ;let

;; 输入自带终端控制序列在渲染前清理。
(let ((layout (highlight-file-layout '("a\x1b;[2Jb") #f (default-breeze-dark-theme)))
     ) ;
  (check (car (layout 80)) => "ab")
) ;let

(check-report)
