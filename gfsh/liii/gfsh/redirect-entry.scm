;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the Apache License, Version 2.0 (the "License");
;; you may not use this file except in compliance with the License.
;; You may obtain a copy of the License at
;;
;; http://www.apache.org/licenses/LICENSE-2.0
;;
;; Unless required by applicable law or agreed to in writing, software
;; distributed under the License is distributed on an "AS IS" BASIS,
;; WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
;; See the License for the specific language governing permissions and limitations
;; under the License.
;;

(define-library (liii gfsh redirect-entry)
  (import (scheme base))
  (export make-redirect-entry redirect-entry? redirect-entry-target
    redirect-entry-written? redirect-entry-written?-set!
  ) ;export
  (begin

    (define-record-type <redirect-entry>
      (make-redirect-entry target written?)
      redirect-entry?
      (target redirect-entry-target)
      (written? redirect-entry-written? redirect-entry-written?-set!)
    ) ;define-record-type

  ) ;begin
) ;define-library
