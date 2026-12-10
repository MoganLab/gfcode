(define-library (liii gfsh builtin rm)
  (import (scheme base) (liii os) (liii path) (liii sys))
  (export rm-worker-command)
  (begin
    ;; Resolve once at load time, not relative to the user's current directory.
    (define worker
      (path->string
        (path-join (path-parent (path (library-file))) "recycle.py")
      ) ;path->string
    ) ;define
    (define (rm-worker-command args)
      (append (list (if (os-windows?) "python.exe" "/usr/bin/python3") "-I" worker)
        args
      ) ;append
    ) ;define
  ) ;begin
) ;define-library
