;; pi-first-block-from-content
;; 从消息内容 content 中安全提取第一个数据块对象。
;;
;; 语法
;; ----
;; (pi-first-block-from-content c)
;;
;; 参数
;; ----
;; c : (or vector? list? any?)，消息的 content 字段，支持向量、块列表
;;     或字符串列表（首项为字符串）。
;;
;; 返回值
;; ----
;; any?，第一个数据块对象（字符串首项转 pi-text-block，alist JSON 块
;; 转 pi-block，其余 alist 原样返回）；若为空或格式不匹配则返回 '()。

(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi agent tools-shared)
) ;import

(check-set-mode! 'report-failed)

;; 1. 从向量中提取首个块（JSON 块 alist 转 pi-block）
(let* ((vec (vector '((type . "text") (text . "hello"))))
       (blk (pi-first-block-from-content vec))
      ) ;
  (check-true (pi-text-block? blk))
  (check (pi-text-block-text blk) => "hello")
) ;let*

;; 2. 从列表中提取首个 alist 块（同样转 pi-block）
(let* ((lst (list '((type . "text") (text . "world"))))
       (blk (pi-first-block-from-content lst))
      ) ;
  (check-true (pi-text-block? blk))
  (check (pi-text-block-text blk) => "world")
) ;let*

;; 3. 从列表中提取 pi-block record
(let* ((blk (pi-text-block "record text")) (lst (list blk)))
  (check (pi-first-block-from-content lst) => blk)
) ;let*

;; 4. 空向量、空列表或非结构类型返回 '()
(check (pi-first-block-from-content #()) => '())
(check (pi-first-block-from-content '()) => '())
(check (pi-first-block-from-content "string-not-block") => '())

;; 5. 首项为字符串的 content：转文本块而非被当作无块
(let ((blk (pi-first-block-from-content '("hello" "world"))))
  (check-true (pi-text-block? blk))
  (check (pi-text-block-text blk) => "hello")
) ;let

;; 6. 向量首项为字符串同样转文本块
(let ((blk (pi-first-block-from-content (vector "vec-str"))))
  (check-true (pi-text-block? blk))
  (check (pi-text-block-text blk) => "vec-str")
) ;let

(check-report)
