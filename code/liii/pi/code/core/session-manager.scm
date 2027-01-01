;;
;; Ported from @earendil-works/pi-coding-agent (https://github.com/earendil-works/pi)
;; Original work Copyright (c) 2025 Mario Ortiz Manero / Earendil Works
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core session-manager)
  (import (scheme base)
    (scheme file)
    (liii string)
    (liii list)
    (liii path)
    (liii json)
    (liii uuid)
    (liii sort)
    (liii time)
    (liii pi code cli args)
    (liii pi code config query)
    (liii pi code core tools bash)
    (liii pi code core tools read)
    (liii pi ai config settings)
    (liii pi ai template)
    (liii pi ai types)
    (liii pi ai message)
    (liii pi code core session-entry)
    (liii pi code core session-manager normalize)
    (liii pi code core session-manager messages)
    (liii pi code core session-manager append)
  ) ;import
  (export encode-cwd-to-session-dirname get-session-dir get-sessions-root
    make-session-file-path resolve-session-dir read-session-history
    read-session-id append-session-entry! append-session-entry-at-leaf!
    find-latest-session-file save-session-header! save-session-message!
    setup-session-file setup-initial-messages persist-new-messages!
    find-last-session-message-id pi-normalize-session-msg append-bash-execution!
    append-session-state-entry! resolve-resume-session-file assoc
    pi-entry-to-context-messages
  ) ;export
  (begin

    (define (resolve-resume-session-file parsed sdir)
      (let ((explicit (pi-args-ref parsed 'session-file)))
        (cond
          (explicit
            (or (resolve-explicit-session explicit sdir)
              (error 'value-error
                (string-append "--session: no session matches " (object->string explicit))
                explicit
              ) ;error
            ) ;or
          ) ;explicit
          ((and (pi-args-ref parsed 'continue) sdir) (find-latest-session-file sdir))
          (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (resolve-explicit-session value sdir)
      (let ((value (cond ((string? value) value)
                         ((path? value) (path->string value))
                         (else #f)
                   ) ;cond
            ) ;value
           ) ;
        (cond ((not value) #f)
              ((path-file? value) value)
              ((or (string-contains? value "/") (string-contains? value "\\"))
               (error 'value-error
                 (string-append (if (path-exists? value)
                                  "--session: not a session file: "
                                  "--session: session file not found: "
                                ) ;if
                   value
                 ) ;string-append
               ) ;error
              ) ;
              (else (%resolve-session-by-id value sdir))
        ) ;cond
      ) ;let
    ) ;define

    (define (%resolve-session-by-id value sdir)
      (let* ((id (string-trim-both value))
             (dir (if (and sdir (file-exists? sdir)) sdir #f))
            ) ;
        (if (or (string-null? id) (not dir)) #f (%glob-newest-session dir id))
      ) ;let*
    ) ;define

    (define (%glob-newest-session dir id)
      (let ((files (path-glob dir (string-append "*" id "*.jsonl"))))
        (if (null? files)
          #f
          (let ((sorted
                  (list-sort (lambda (a b) (string>? (path->string a) (path->string b))) files)
                ) ;sorted
               ) ;
            (path->string (car sorted))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%init-new-session-file sdir cwd)
      (path-mkdir sdir :parents #t :exist-ok #t)
      (let* ((sid (uuid7))
             (now-iso (pi-iso-8601-utc-now))
             (fp (make-session-file-path sdir now-iso sid))
            ) ;
        (save-session-header! fp sid now-iso cwd)
        (values fp sdir)
      ) ;let*
    ) ;define

    (define (setup-session-file parsed cfg cwd)
      (if (pi-args-ref parsed 'no-session)
        (values #f #f)
        (let* ((sdir (resolve-session-dir parsed cfg cwd))
               (resume (resolve-resume-session-file parsed sdir))
              ) ;
          (if resume (values resume sdir) (%init-new-session-file sdir cwd))
        ) ;let*
      ) ;if
    ) ;define

    (define (setup-initial-messages parsed initial-msg sdir)
      (let* ((user-msg (if (not (string-null? initial-msg)) (list (pi-user-message initial-msg)) '())
             ) ;user-msg
             (source (resolve-resume-session-file parsed sdir))
            ) ;
        (if source (append (read-session-history source) user-msg) user-msg)
      ) ;let*
    ) ;define

    (define (%append-bash-once! sfile command out exit-code excluded?)
      (let* ((msg
               (append (list (cons "role" "bashExecution")
                         (cons "command" command)
                         (cons "output" out)
                         (cons "exitCode" exit-code)
                       ) ;list
                 (if excluded? (list (cons "excludeFromContext" #t)) '())
               ) ;append
             ) ;msg
             (mid (uuid4))
             (now-iso (pi-iso-8601-utc-now))
             (entry (pi-session-message-entry mid (find-last-session-message-id sfile) now-iso msg)
             ) ;entry
            ) ;
        (append-session-entry! sfile (json->string (pi-session-entry->json entry)))
        mid
      ) ;let*
    ) ;define

    (define (append-bash-execution! sfile command output exit-code . opts)
      (let ((excluded? (and (pair? opts) (car opts))))
        (if (not sfile)
          #f
          (let ((out (pi-truncate-bash-output output)))
            (let loop
              ((attempt 0))
              (or (catch #t
                    (lambda () (%append-bash-once! sfile command out exit-code excluded?))
                    (lambda args #f)
                  ) ;catch
                (if (< attempt 5)
                  (begin
                    (sleep 0.05)
                    (loop (+ attempt 1))
                  ) ;begin
                  (error 'io-error
                    (string-append "cannot append bash execution entry: "
                      (if (string? sfile) sfile (path->string sfile))
                    ) ;string-append
                  ) ;error
                ) ;if
              ) ;or
            ) ;let
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define* (persist-new-messages! sfile init-msgs all-final-msgs (persisted-count #f))
      (when sfile
        (let ((old-len (or persisted-count (length init-msgs)))
              (total-len (length all-final-msgs))
              (current-parent-id (find-last-session-message-id sfile))
             ) ;
          (when (> total-len old-len)
            (for-each
              (lambda (m)
                (let* ((mid (uuid4))
                       (now-iso (pi-iso-8601-utc-now))
                       (entry (pi-session-message-entry mid current-parent-id now-iso m))
                      ) ;
                  (append-session-entry! sfile (json->string (pi-session-entry->json entry)))
                  (set! current-parent-id mid)
                ) ;let*
              ) ;lambda
              (drop all-final-msgs old-len)
            ) ;for-each
          ) ;when
        ) ;let
      ) ;when
    ) ;define*

    (define (encode-cwd-to-session-dirname cwd)
      (let* ((s (path->string (path cwd)))
             (stripped
               (if
                 (and (> (string-length s) 0)
                   (let ((c (string-ref s 0)))
                     (or (char=? c #\/) (char=? c #\\))
                   ) ;let
                 ) ;and
                 (substring s 1 (string-length s))
                 s
               ) ;if
             ) ;stripped
             (no-bs (string-replace stripped "\\" "-"))
             (no-slash (string-replace no-bs "/" "-"))
            ) ;
        (string-append "--" (string-replace no-slash ":" "-") "--")
      ) ;let*
    ) ;define

    (define (get-sessions-root agent-dir)
      (path->string (path-join agent-dir "sessions"))
    ) ;define

    (define (get-session-dir agent-dir cwd)
      (let ((dirname (encode-cwd-to-session-dirname cwd)))
        (path->string (path-join (get-sessions-root agent-dir) dirname))
      ) ;let
    ) ;define

    (define (%non-empty-session-path s)
      (and (string? s) (not (string-null? (string-trim-both s))) s)
    ) ;define

    (define (resolve-session-dir parsed cfg cwd . opt-env)
      (let* ((env (if (pair? opt-env) (car opt-env) #f))
             (cli-dir (%non-empty-session-path (pi-args-ref parsed 'session-dir)))
             (env-dir (%non-empty-session-path (lookup-env-var "PI_CODING_AGENT_SESSION_DIR" env))
             ) ;env-dir
             (settings (pi-cfg-ref cfg 'settings))
             (settings-dir
               (%non-empty-session-path (cond ((not settings) #f)
                                              ((pi-settings? settings) (pi-settings-session-dir settings))
                                              ((assoc 'session-dir settings) => cdr)
                                              (else #f)
                                        ) ;cond
               ) ;%non-empty-session-path
             ) ;settings-dir
             (override (or cli-dir env-dir settings-dir))
            ) ;
        (if override
          (pi-resolve-path override cwd)
          (get-session-dir (pi-cfg-ref cfg 'agent-dir) cwd)
        ) ;if
      ) ;let*
    ) ;define

    (define (make-session-file-path session-dir timestamp-iso session-id)
      (let ((safe-time (string-replace (string-replace timestamp-iso ":" "-") "." "-")))
        (path->string (path-join session-dir (string-append safe-time "_" session-id ".jsonl"))
        ) ;path->string
      ) ;let
    ) ;define

    (define (read-session-id file)
      (call-with-input-file file
        (lambda (port)
          (let* ((line (read-line port))
                 (header (and (string? line) (json->pi-session-entry (string->json line))))
                 (id (and (pi-session-header-entry? header) (pi-session-header-entry-id header)))
                ) ;
            (unless (and (string? id) (not (string-null? id)))
              (value-error "read-session-id: expected session header with nonempty id")
            ) ;unless
            id
          ) ;let*
        ) ;lambda
      ) ;call-with-input-file
    ) ;define

    (define (save-session-header! file-path session-id timestamp-iso cwd)
      (append-session-entry! file-path
        (json->string (pi-session-entry->json (pi-session-header-entry session-id timestamp-iso cwd 3)
                      ) ;pi-session-entry->json
        ) ;json->string
      ) ;append-session-entry!
    ) ;define

    (define (save-session-message! file-path message-json-str id parent-id timestamp-iso)
      (let ((entry
              (if (string? message-json-str)
                (string-append "{\"type\":\"message\",\"id\":\""
                  id
                  "\",\"parentId\":"
                  (if parent-id (string-append "\"" parent-id "\"") "null")
                  ",\"timestamp\":\""
                  timestamp-iso
                  "\",\"message\":"
                  message-json-str
                  "}"
                ) ;string-append
                (json->string (pi-session-entry->json (pi-session-message-entry id parent-id timestamp-iso message-json-str)
                              ) ;pi-session-entry->json
                ) ;json->string
              ) ;if
            ) ;entry
           ) ;
        (append-session-entry! file-path entry)
      ) ;let
    ) ;define

    (define (%extract-msg-from-line line)
      (let ((trimmed (string-trim line)))
        (if (<= (string-length trimmed) 0)
          #f
          (let* ((parsed (catch #t (lambda () (string->json trimmed)) (lambda _ #f)))
                 (type-pair (and parsed (assoc "type" parsed)))
                 (msg-pair (and type-pair
                             (string? (cdr type-pair))
                             (string=? (cdr type-pair) "message")
                             (assoc "message" parsed)
                           ) ;and
                 ) ;msg-pair
                ) ;
            (and type-pair msg-pair (pi-normalize-session-msg (cdr msg-pair)))
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (read-session-history file-path)
      (let ((p-str (if (string? file-path) file-path (path->string file-path))))
        (if (not (file-exists? p-str))
          '()
          (let ((lines (path-read-lines p-str)) (messages '()))
            (for-each
              (lambda (line)
                (let ((msg (%extract-msg-from-line line)))
                  (if msg (set! messages (cons msg messages)))
                ) ;let
              ) ;lambda
              lines
            ) ;for-each
            (reverse messages)
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (find-latest-session-file session-dir)
      (let ((dir-str (if (string? session-dir) session-dir (path->string session-dir))))
        (if (not (file-exists? dir-str))
          #f
          (let ((files (path-glob dir-str "*.jsonl")))
            (if (null? files)
              #f
              (let* ((str-files
                       (map (lambda (f) (if (string? f) f (path->string f))) files)
                     ) ;str-files
                     (sorted (list-sort (lambda (a b) (string>? a b)) str-files))
                    ) ;
                (car sorted)
              ) ;let*
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
