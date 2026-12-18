;;;; test-core.lisp --- regression checks for the SVG generation core
;;;;
;;;; Load with:  sbcl --non-interactive --load test/test-core.lisp
;;;;
;;;; Unlike the gallery scripts, these checks assert on generated markup:
;;;; frame attribute evaluation, numeric serialization, marker references,
;;;; dynamic marker sizes, invalid marker scales, and error-safe nesting.

(ql:quickload :svg :silent t)

(in-package #:svg)

(defun %core-test-file (label)
  (merge-pathnames (format nil "svg-core-~a-~d.svg"
                           label (random 1000000 (make-random-state t)))
                   (uiop:temporary-directory)))

(let ((pass 0) (fail 0))
  (flet ((check (ok label)
           (if ok (incf pass) (incf fail))
           (format t "~:[FAIL~;ok  ~] ~a~%" ok label)))
    (clear-all-markers)
    (clear-default-attributes)

    ;; frame/cartesian-frame must evaluate variables, not quote them.
    (let ((file (%core-test-file "frame"))
          (w 100) (h 60))
      (unwind-protect
           (progn
             (with-svg (file 200 200)
               (cartesian-frame (:x 10 :y 10 :width w :height h)
                 (line (p 0 0) (p w h) :stroke "red")))
             (let ((text (uiop:read-file-string file)))
               (check (search "width=\"100\"" text)
                      "cartesian-frame evaluates a width variable")
               (check (search "height=\"60\"" text)
                      "cartesian-frame evaluates a height variable")
               (check (search "translate(0, 60) scale(1, -1)" text)
                      "cartesian-frame derives the flip from the runtime height")
               (check (null (search "url(#w)" text))
                      "a variable is not serialized as a marker reference")
               (check (null (search "url(#h)" text))
                      "a height variable is not serialized as a marker reference")))
        (ignore-errors (delete-file file))))

    ;; Rationals are reals too: small values must not collapse to "0.00".
    (check (not (string= "0.00" (fmt 1/1000)))
           "fmt keeps a small rational value")
    (check (search "e-" (string-downcase (fmt 1/1000)))
           "fmt uses scientific notation for a small rational")

    ;; Root dimensions go through the same formatter as all other numbers.
    (let ((file (%core-test-file "width")))
      (unwind-protect
           (progn
             (with-svg (file (/ 800 3) 600)
               (circle (p 10 10) 5))
             (check (search "width=\"266.67\"" (uiop:read-file-string file))
                    "root width formats a rational instead of printing a ratio"))
        (ignore-errors (delete-file file))))

    ;; Only registered marker names are marker references.
    (check (string= "block" (serialize-value 'block))
           "an ordinary keyword symbol serializes as a keyword value")
    (check (string= "t" (serialize-value t))
           "T serializes as a keyword value, not as url(#t)")
    (define-arrow core-test-marker)
    (check (string= "url(#core-test-marker)" (serialize-value 'core-test-marker))
           "a registered marker still serializes as a marker reference")

    ;; Built-in marker macros accept runtime sizes.
    (let ((file (%core-test-file "dynamic-marker"))
          (mw 20) (mh 12))
      (unwind-protect
           (progn
             (clear-all-markers)
             (define-arrow dynamic-marker :markerwidth mw :markerheight mh)
             (with-svg (file 100 100)
               (line (p 10 10) (p 90 10)
                     :stroke "black" :marker-end 'dynamic-marker))
             (let ((text (uiop:read-file-string file)))
               (check (search "markerWidth=\"20\"" text)
                      "dynamic marker width is emitted")
               (check (search "markerHeight=\"12\"" text)
                      "dynamic marker height is emitted")
               (check (search "L20,6.00" text)
                      "marker path geometry uses the runtime size")))
        (ignore-errors (delete-file file))))

    (check (handler-case
               (progn (resolve-scale '(2 3 4)) nil)
             (error () t))
           "an invalid marker scale signals instead of silently becoming (1 1)")

    ;; Errors inside nested frames must still leave balanced closing tags.
    (let ((file (%core-test-file "frame-error")))
      (unwind-protect
           (progn
             (handler-case
                 (with-svg (file 100 100)
                   (frame (:x 0 :y 0 :width 50 :height 50)
                     (error "frame boom")))
               (error () nil))
             (let ((text (uiop:read-file-string file)))
               (check (= 2 (length (ppcre:all-matches-as-strings "</svg>" text)))
                      "an error in a nested frame closes both SVG elements")))
        (ignore-errors (delete-file file))))

    (let ((file (%core-test-file "plot-error")))
      (unwind-protect
           (progn
             (handler-case
                 (with-svg (file 100 100)
                   (plot-frame (:x 0 :y 0 :width 50 :height 50
                                :xmin 0 :xmax 1 :ymin 0 :ymax 1
                                :xtics 0.5 :ytics 0.5)
                     (error "plot boom")))
               (error () nil))
             (let ((text (uiop:read-file-string file)))
               (check (= 2 (length (ppcre:all-matches-as-strings "</svg>" text)))
                      "an error in plot-frame closes both SVG elements")))
        (ignore-errors (delete-file file))))

    (clear-all-markers)
    (clear-default-attributes)
    (format t "~%~d passed, ~d failed~%" pass fail)
    (when (plusp fail)
      (error "core regression tests failed"))))
