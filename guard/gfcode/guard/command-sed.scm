;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command-sed)
  (import (scheme base)
    (liii list)
    (srfi srfi-13)
  ) ;import
  (export parse-sed sed-permissions)
  (begin

    ;; 权限请求：'(write PATH)。PATH 为字符串或 'unknown-write-target。
    ;; 返回列表，无写操作时为空。
    (define (write-permission path)
      (list 'write path)
    ) ;define

    (define (starts-with? s prefix)
      (string-prefix? prefix s)
    ) ;define

    (define (option=? s opt)
      (or (string=? s opt)
        (let ((prefix (string-append opt "=")))
          (string-prefix? prefix s)
        ) ;let
      ) ;or
    ) ;define

    ;; 识别就地修改选项，返回 (suffix . rest)：
    ;;   suffix 为字符串（带后缀）或 'in-place（无后缀就地）。
    ;;   rest 为消费该选项后剩余参数。非就地返回 #f。
    ;; 仅识别后缀与选项粘连的形式，便携且无歧义：
    ;;   -i.bak / -ibak / -i=.bak：就地修改，后缀为 -i 之后的部分
    ;;     （含等号时去掉等号，空后缀视为无后缀）。
    ;;   --in-place / --in-place=SUFFIX：长形式，等号后为后缀。
    ;;   裸 -i 不接受后续参数作后缀（避免与脚本/文件参数歧义）。
    ;; 合并短选项集群中的 i 也算就地（如 -ni 视为 -n -i），
    ;; 此时该集群词整体消费，后续按无后缀就地处理。
    (define (try-in-place arg rest)
      (cond
       ((string=? arg "-i")
        (cons 'in-place rest)
       ) ;
       ((starts-with? arg "-i")
        (let* ((after (substring arg 2))
               (clean (if (string-prefix? "=" after)
                         (substring after 1)
                         after))
              ) ;let*
          (if (string-null? clean)
            (cons 'in-place rest)
            (cons clean rest)
          ) ;if
        ) ;let*
       ) ;
       ((string=? arg "--in-place")
        (cons 'in-place rest)
       ) ;
       ((starts-with? arg "--in-place=")
        (cons (substring arg (string-length "--in-place=")) rest)
       ) ;
       ((and (starts-with? arg "-")
          (not (starts-with? arg "--"))
          (string-contains (substring arg 1) "i")
        ) ;and
        (cons 'in-place rest)
       ) ;
       (else #f)
      ) ;cond
    ) ;define

    ;; 参数解析状态：就地标记、后缀、脚本列表、文件列表。
    ;; 遇 -e/-f 的脚本参数不当作文件，其余非选项词为脚本或文件。
    ;; 构造带标签的解析结果关联列表，供 sed-permissions 取用。
    (define (finish in-place? backup-suffix scripts files)
      (list (cons 'in-place? in-place?)
        (cons 'backup-suffix backup-suffix)
        (cons 'scripts scripts)
        (cons 'files files))
    ) ;define

    (define (parse-loop args in-place? backup-suffix scripts files)
      (cond
       ((null? args)
        (finish in-place? backup-suffix (reverse scripts) (reverse files))
       ) ;
       ;; 动态参数（#f）：当作操作数（脚本或文件），不当作选项解析。
       ((not (string? (car args)))
        (if (null? scripts)
          (parse-loop (cdr args)
            in-place?
            backup-suffix
            (cons (car args) scripts)
            files
          ) ;parse-loop
          (parse-loop (cdr args)
            in-place?
            backup-suffix
            scripts
            (cons (car args) files)
          ) ;parse-loop
        ) ;if
       ) ;
       ;; -- 之后全为操作数：第一个（若仍无脚本）作脚本，其余作文件，
       ;; 与已收集的文件合并。files 在循环中为前向累积（最新在前），
       ;; -- 后的操作数为自然顺序，故先反转已收集的文件再追加操作数，
       ;; 得到自然顺序的最终文件列表，直接构造关联列表（不再反转）。
       ((string=? (car args) "--")
        (let ((operands (cdr args))
              (prior-files (reverse files))
             ) ;let
          (if (null? operands)
            (finish in-place? backup-suffix (reverse scripts) prior-files)
            (if (null? scripts)
              (finish in-place?
                backup-suffix
                (append (reverse scripts) (list (car operands)))
                (append prior-files (cdr operands)))
              (finish in-place?
                backup-suffix
                (reverse scripts)
                (append prior-files operands))
            ) ;if
          ) ;if
        ) ;let
       ) ;
       ((option=? (car args) "-e")
        (if (pair? (cdr args))
          (parse-loop (cddr args)
            in-place?
            backup-suffix
            (cons (cadr args) scripts)
            files
          ) ;parse-loop
          (finish in-place? backup-suffix (reverse scripts) (reverse files))
        ) ;if
       ) ;
       ((option=? (car args) "-f")
        (if (pair? (cdr args))
          (parse-loop (cddr args)
            in-place?
            backup-suffix
            (cons (cadr args) scripts)
            files
          ) ;parse-loop
          (finish in-place? backup-suffix (reverse scripts) (reverse files))
        ) ;if
       ) ;
       ((starts-with? (car args) "-e")
        (parse-loop (cdr args)
          in-place?
          backup-suffix
          (cons (substring (car args) 2) scripts)
          files
        ) ;parse-loop
       ) ;
       ((starts-with? (car args) "-f")
        (parse-loop (cdr args)
          in-place?
          backup-suffix
          (cons (substring (car args) 2) scripts)
          files
        ) ;parse-loop
       ) ;
       ((starts-with? (car args) "--expression=")
        (parse-loop (cdr args)
          in-place?
          backup-suffix
          (cons (substring (car args) (string-length "--expression=")) scripts)
          files
        ) ;parse-loop
       ) ;
       ((starts-with? (car args) "--file=")
        (parse-loop (cdr args)
          in-place?
          backup-suffix
          (cons (substring (car args) (string-length "--file=")) scripts)
          files
        ) ;parse-loop
       ) ;
       (else
        (let ((ip (try-in-place (car args) (cdr args))))
          (cond
           (ip
            (let ((suffix (car ip)))
              (cond
               ((eq? suffix 'in-place)
                (parse-loop (cdr ip)
                  #t
                  (if in-place? backup-suffix #f)
                  scripts
                  files
                ) ;parse-loop
               ) ;
               ((string? suffix)
                (parse-loop (cdr ip)
                  #t
                  suffix
                  scripts
                  files
                ) ;parse-loop
               ) ;
               (else
                (parse-loop (cdr ip)
                  in-place?
                  backup-suffix
                  scripts
                  files
                ) ;parse-loop
               ) ;
              ) ;cond
            ) ;let
           ) ;
           ;; 以 - 开头的其余词当作不关心的通用选项跳过（如 -n/-s/-z），
           ;; 不作脚本也不作文件；其余非选项词为脚本或文件。
           ((string-prefix? "-" (car args))
            (parse-loop (cdr args)
              in-place?
              backup-suffix
              scripts
              files
            ) ;parse-loop
           ) ;
           ((null? scripts)
            (parse-loop (cdr args)
              in-place?
              backup-suffix
              (cons (car args) scripts)
              files
            ) ;parse-loop
           ) ;
           (else
            (parse-loop (cdr args)
              in-place?
              backup-suffix
              scripts
              (cons (car args) files)
            ) ;parse-loop
           ) ;
          ) ;cond
        ) ;let
       ) ;
      ) ;cond
    ) ;define

    ;; 解析 sed 参数。argv 为已静态展开的参数字符串列表
    ;; （动态参数以 #f 占位，表示无法静态确定）。
    ;; 返回关联列表：
    ;;   in-place?      : 是否就地修改
    ;;   backup-suffix  : 备份后缀字符串或 #f
    ;;   scripts        : 脚本列表（-e/-f 或首个非选项词）
    ;;   files          : 输入文件列表
    (define (parse-sed argv)
      (parse-loop argv #f #f '() '())
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (sed-files parsed)
      (assoc-ref 'files parsed)
    ) ;define

    (define (sed-in-place? parsed)
      (assoc-ref 'in-place? parsed)
    ) ;define

    (define (sed-backup parsed)
      (assoc-ref 'backup-suffix parsed)
    ) ;define

    ;; 根据解析结果产生写权限请求。
    ;; 仅就地修改写原文件；带备份后缀时备份文件名 = 原文件名 + 后缀。
    ;; 动态参数（#f）标记为 unknown-write-target。
    (define (sed-permissions parsed)
      (if (not (sed-in-place? parsed))
        '()
        (let ((files (sed-files parsed))
              (suffix (sed-backup parsed))
             ) ;
          (if (null? files)
            (list (write-permission 'unknown-write-target))
            (append-map
              (lambda (f)
                (let ((target (if (string? f) f 'unknown-write-target)))
                  (if (string? suffix)
                    (list (write-permission target)
                      (write-permission
                        (if (string? f) (string-append f suffix) 'unknown-write-target)
                      ) ;write-permission
                    ) ;list
                    (list (write-permission target))
                  ) ;if
                ) ;let
              ) ;lambda
              files
            ) ;append-map
          ) ;if
        ) ;let
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
