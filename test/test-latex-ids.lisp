;;;; test-latex-ids.lisp --- ids in embedded dvisvgm output must be unique
;;;;
;;;; Load with:  sbcl --non-interactive --load test/test-latex-ids.lisp
;;;;
;;;; The second half needs the external latex + dvisvgm tools; the
;;;; namespace-latex-ids checks run either way.

(ql:quickload :svg :silent t)

(in-package #:svg)

(defun %tool-present-p (program)
  (handler-case
      (zerop (nth-value 2 (uiop:run-program (list program "--version")
                                            :ignore-error-status t
                                            :output nil :error-output nil)))
    (error () nil)))

(let ((pass 0) (fail 0))
  (flet ((check (ok label)
           (if ok (incf pass) (incf fail))
           (format t "~:[FAIL~;ok  ~] ~a~%" ok label)))
    ;; A synthetic dvisvgm-shaped document: ids, xlink:href, href, url(#...),
    ;; and attributes whose names merely end in id/href must not be touched.
    (let* ((source (concatenate 'string
                                "<defs>"
                                "<path id='g0-14' d='M0 0'/>"
                                "<path id=\"g1-2\" d='M1 1'/>"
                                "</defs>"
                                "<g id='page1'>"
                                "<use xlink:href='#g0-14'/>"
                                "<use href=\"#g1-2\"/>"
                                "<rect style=\"fill:url(#grad)\" data-id='keep' data-href='#keep'/>"
                                "</g>"))
           (out (namespace-latex-ids source "latex-7")))
      (check (search "id='latex-7-g0-14'" out)
             "single-quoted element id is prefixed")
      (check (search "id=\"latex-7-g1-2\"" out)
             "double-quoted element id is prefixed")
      (check (search "id='latex-7-page1'" out)
             "group id is prefixed")
      (check (search "xlink:href='#latex-7-g0-14'" out)
             "xlink:href is rewritten")
      (check (search "href=\"#latex-7-g1-2\"" out)
             "href is rewritten")
      (check (search "style=\"fill:url(#latex-7-grad)\"" out)
             "url(#...) is rewritten")
      (check (search "data-id='keep'" out)
             "an attribute ending in -id is not treated as id")
      (check (search "data-href='#keep'" out)
             "an attribute ending in -href is not treated as href"))

    (if (and (%tool-present-p "latex") (%tool-present-p "dvisvgm"))
        (let ((file (merge-pathnames "svg-latex-ids.svg"
                                     (uiop:temporary-directory))))
          (unwind-protect
               (progn
                 (with-svg (file 400 200)
                   (latex (p 10 20) "$x_i$" :scale 1)
                   (latex (p 10 80) "$\\frac{a}{b}$" :scale 0.5)
                   (latex (p 10 140) "$\\sum_{i=1}^{n} i^2$" :scale 2))
                 (let ((text (uiop:read-file-string file))
                       (ids '())
                       (refs '()))
                   (ppcre:do-register-groups (id)
                       ("id=['\"]([^'\"]+)['\"]" text)
                     (push id ids))
                   (ppcre:do-register-groups (ref)
                       ("(?:xlink:)?href=['\"]#([^'\"]+)['\"]" text)
                     (push ref refs))
                   (ppcre:do-register-groups (ref)
                       ("url\\(['\"]?#([^'\")]+)['\"]?\\)" text)
                     (push ref refs))
                   (check (> (length ids) 3)
                          "three formulas produce their glyph definitions")
                   (check (= (length ids)
                             (length (remove-duplicates ids :test #'string=)))
                          "all element ids in the combined SVG are unique")
                   (check (every (lambda (ref)
                                   (member ref ids :test #'string=))
                                 refs)
                          "every internal reference resolves to an id")
                   (check (every (lambda (id) (search "latex-" id)) ids)
                          "every formula id carries the namespace prefix")
                   (check (and (some (lambda (id) (search "latex-1-" id)) ids)
                               (some (lambda (id) (search "latex-2-" id)) ids)
                               (some (lambda (id) (search "latex-3-" id)) ids))
                          "the three formulas got distinct namespaces")))
            (ignore-errors (delete-file file))))
        (format t "skipping external-LaTeX id integration: latex/dvisvgm not found~%"))

    (format t "~%~d passed, ~d failed~%" pass fail)
    (when (plusp fail)
      (error "latex id tests failed"))))
