;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 模型文件读取：models/<provider>/<model>.json 的定位、解析与目录枚举。
(define-library (liii pi code config model-files)
  (import (scheme base)
    (scheme file)
    (liii base)
    (liii list)
    (liii string)
    (liii os)
    (liii path)
    (liii path stat)
    (liii pi code config user-fs)
  ) ;import
  (export %model-json-name? %find-model-file-by-id %model-file
    %directory-model-ids
  ) ;export
  (begin

    (define (%model-json-name? entry)
      (and (string-ends? entry ".json") (not (string=? entry ".json")))
    ) ;define

    (define (%dir? p)
      (and (file-exists? p) (path-stat-dir? (path-stat p)))
    ) ;define

    (define (%collect-model-files dir prefix)
      (let ((entries
              (catch #t (lambda () (vector->list (listdir dir))) (lambda args '()))
            ) ;entries
           ) ;
        (apply append
          (map
            (lambda (e)
              (cond ((or (string=? e ".") (string=? e "..")) '())
                    (else
                      (let ((full (string-append dir "/" e)))
                        (cond ((%dir? full) (%collect-model-files full (string-append prefix e "/")))
                              ((%model-json-name? e) (list (string-append prefix e)))
                              (else '())
                        ) ;cond
                      ) ;let
                    ) ;else
              ) ;cond
            ) ;lambda
            entries
          ) ;map
        ) ;apply
      ) ;let
    ) ;define

    (define (%find-model-file-by-id config-dir p-id m-id)
      (let ((dir-str (pi-user-config-path config-dir "models" p-id)))
        (let loop
          ((files (if (file-exists? dir-str) (%collect-model-files dir-str "") '())))
          (if (null? files)
            #f
            (let* ((rel (car files))
                   (p (pi-user-config-path config-dir "models" p-id rel))
                   (data (pi-user-read-json p))
                  ) ;
              (if
                (and (pair? data)
                  (equal? (pi-user-dict-ref data "id" (string-remove-suffix rel ".json")) m-id)
                ) ;and
                data
                (loop (cdr files))
              ) ;if
            ) ;let*
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (%model-file config-dir p-id m-id)
      (if (equal? p-id "gfcode-go-cn")
        (%find-model-file-by-id config-dir p-id m-id)
        (let* ((path-str (pi-user-config-path config-dir "models" p-id (string-append m-id ".json"))
               ) ;path-str
               (exists (file-exists? path-str))
               (data (and exists (pi-user-read-json path-str)))
              ) ;
          (cond ((pair? data) data)
                (exists (pi-user-warn (string-append path-str ": JSON 解析失败，已忽略该模型")
                        ) ;pi-user-warn
                  #f
                ) ;exists
                (else (%find-model-file-by-id config-dir p-id m-id))
          ) ;cond
        ) ;let*
      ) ;if
    ) ;define

    (define (%directory-model-ids config-dir p-id)
      (let ((dir-str (pi-user-config-path config-dir "models" p-id)))
        (if (file-exists? dir-str)
          (map
            (lambda (rel)
              (let ((fallback (string-remove-suffix rel ".json")))
                (if (equal? p-id "gfcode-go-cn")
                  (pi-user-dict-ref (pi-user-read-json (string-append dir-str "/" rel))
                    "id"
                    fallback
                  ) ;pi-user-dict-ref
                  fallback
                ) ;if
              ) ;let
            ) ;lambda
            (%collect-model-files dir-str "")
          ) ;map
          '()
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
