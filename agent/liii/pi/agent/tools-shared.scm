;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 工具调用批次分发共享的小工具：字段提取与结果文本/块抽取，
;; 供 (liii pi agent tools) 与 (liii pi agent tools-exec) 共用。
(define-library (liii pi agent tools-shared)
  (import (scheme base)
    (liii json)
    (liii string)
    (liii list)
    (liii pi ai message)
    (liii pi ai tools result)
    (liii pi agent tools-compat)
  ) ;import
  (export pi-agent-assoc-val pi-first-block-from-content
    pi-extract-tool-result-text pi-make-tool-result-msg %tool-call-fields
    %extract-tool-result-content-blocks extract-assistant-text
    %format-error-info
  ) ;export
  (begin

    ;; obj 可能是执行器返回的任意形状（字符串 / #f / vector / 非 alist 的
    ;; pair 如 (1 2)、("a" "b")、点对）：非 alist 时直接返回默认值，
    ;; 不让 assoc 抛 type-error 拖垮调用方
    (define (pi-agent-assoc-val key alt-key obj default-val)
      (if (%alist? obj)
        (let ((pair (or (assoc key obj) (assoc alt-key obj))))
          (if (pair? pair) (cdr pair) default-val)
        ) ;let
        default-val
      ) ;if
    ) ;define

    ;; 将异常 info 格式化为可读文本：(error 'boom "msg") 的 info 为
    ;; (("msg"))，需递归拆包取字符串；s7 原生错误（如 type-error）的
    ;; info 为（格式串 . 参数），用 format 插值；插值失败时退回
    ;; object->string，保证格式化本身不再抛异常
    (define (%format-error-info info)
      (cond ((null? info) "An error occurred")
            ((string? (car info)) (%interpolate-error-info info))
            ((pair? (car info)) (%format-error-info (car info)))
            (else (object->string info))
      ) ;cond
    ) ;define

    (define (%interpolate-error-info info)
      (if (null? (cdr info))
        (car info)
        (catch #t
          (lambda () (apply format #f (car info) (cdr info)))
          (lambda (tag . rest) (object->string info))
        ) ;catch
      ) ;if
    ) ;define

    (define (pi-first-block-from-content c)
      (cond
       ((and (vector? c) (> (vector-length c) 0)) (vector-ref c 0))
       ((and (pair? c) (or (pair? (car c)) (pi-block? (car c)))) (car c))
       (else '())
      ) ;cond
    ) ;define

    (define (pi-extract-tool-result-text res)
      (let* ((c (cond ((pi-tool-result? res) (pi-tool-result-content res))
                      ((pi-tool-result-message? res) (pi-tool-result-message-content res))
                      ((pair? res) (pi-agent-assoc-val 'content "content" res #()))
                      (else #())
                ) ;cond
             ) ;c
             (first-blk (pi-first-block-from-content c))
             (blk (%maybe-json-block first-blk))
            ) ;
        (if (pi-text-block? blk)
          (pi-text-block-text blk)
          (pi-agent-assoc-val 'text "text" first-blk "")
        ) ;if
      ) ;let*
    ) ;define

    (define (%extract-tool-result-content-blocks res)
      (%to-block-list (cond ((pi-tool-result? res) (pi-tool-result-content res))
                            ((pi-tool-result-message? res) (pi-tool-result-message-content res))
                            ((pair? res) (pi-agent-assoc-val 'content "content" res #()))
                            (else res)
                      ) ;cond
      ) ;%to-block-list
    ) ;define

    ;; content 是单个对象（alist：首项的键为原子）时整体转一个块；
    ;; 列表 / 向量则逐元素归一化，字符串元素转文本块，避免把
    ;; ("hello") 这类非 alist 的 pair 整体交给 assoc 抛 type-error
    (define (%single-object-content? content)
      (and (pair? content) (%alist? content) (not (pair? (car (car content)))))
    ) ;define

    (define (%content-item->block x)
      (cond ((pi-block? x) x)
            ((string? x) (pi-text-block x))
            (else (%maybe-json-block x))
      ) ;cond
    ) ;define

    (define (%content->block-list content)
      (cond ((%single-object-content? content) (list (%maybe-json-block content)))
            ((vector? content) (map %content-item->block (vector->list content)))
            ((pair? content) (map %content-item->block content))
            (else (%to-block-list content))
      ) ;cond
    ) ;define

    (define* (pi-make-tool-result-msg id name content is-err (details #f))
      (pi-tool-result-message id
        name
        (%content->block-list content)
        is-err
        :details details
      ) ;pi-tool-result-message
    ) ;define*

    (define (%collect-text-blocks blks)
      (map pi-text-block-text (filter pi-text-block? (%to-block-list blks)))
    ) ;define

    (define (extract-assistant-text msg)
      (let ((m (%maybe-json-msg msg)))
        (string-join
          (%collect-text-blocks (cond ((pi-assistant-message? m) (pi-assistant-message-content m))
                                      ((pi-user-message? m) (pi-user-message-content m))
                                      ((pi-tool-result-message? m) (pi-tool-result-message-content m))
                                      (else (pi-agent-assoc-val 'content "content" m '()))
                                ) ;cond
          ) ;%collect-text-blocks
          "\n"
        ) ;string-join
      ) ;let
    ) ;define

    (define (%tool-call-fields call)
      (let ((c (%maybe-json-block call)))
        (if (pi-tool-call-block? c)
          (values (pi-tool-call-block-id c)
            (pi-tool-call-block-name c)
            (pi-tool-call-block-arguments c)
          ) ;values
          (values (pi-agent-assoc-val 'id "id" call "")
            (pi-agent-assoc-val 'name "name" call "")
            (pi-agent-assoc-val 'arguments "arguments" call '())
          ) ;values
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
