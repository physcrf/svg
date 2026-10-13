;;;; test-math-tree.lisp --- the svg-tex front ends (math-tree / math-mode)
;;;;
;;;; Load with:  sbcl --non-interactive --load test/test-math-tree.lisp
;;;;
;;;; These two front ends had no coverage at all, which is how both kept
;;;; writing a radical's index into the wrong node slot, and how a script
;;;; hung on a \left...\right base vanished. Each check pins the slot the
;;;; engine actually reads: MAKE-RADICAL reads N-INDEX (not N-SUPSCR), and
;;;; mlist_to_hlist skips script handling at :left, so a script must never be
;;;; left on a bare left_noad.

(ql:quickload :svg :silent t)

(in-package #:svg)

(defun test-mchar-tree (family code)
  "A single-character math tree for FAMILY/CODE."
  (svg-tex:make-math-char-tree (svg-tex:make-mchar :family family :code code)))

(defun test-math-tree ()
  (format t "~%=== Test svg-tex front ends (math-tree / math-mode) ===~%")
  (let ((pass 0) (fail 0))
    (flet ((check (ok label)
             (if ok (incf pass) (incf fail))
             (format t "~:[FAIL~;ok  ~] ~a~%" ok label)))
      ;; 1. a radical's index belongs in the crook: MAKE-RADICAL reads N-INDEX,
      ;;    so N-SUPSCR would leave the crook empty and hang the index outside.
      (let ((n (svg-tex:math-tree-to-mlist
                (svg-tex:make-radical-tree (test-mchar-tree 1 120)
                                           (test-mchar-tree 0 51)))))
        (check (eq :sub-mlist (svg-tex:field-type (svg-tex:n-index n)))
               "math-tree: \\sqrt[3] index is in N-INDEX")
        (check (svg-tex:field-empty-p (svg-tex:n-supscr n))
               "math-tree: the index is not also a superscript"))
      ;; 2. \left...\right must compile to one atom, so ^/_ have something to
      ;;    hang on (a left_noad's script is dropped by mlist_to_hlist).
      (let* ((delim (svg-tex:make-delimited-tree (test-mchar-tree 0 40)
                                                 (test-mchar-tree 1 120)
                                                 (test-mchar-tree 0 41)))
             (n (svg-tex:math-tree-to-mlist
                 (svg-tex:make-subscript-tree delim (test-mchar-tree 0 50)))))
        (check (eq :inner (svg-tex:n-type n))
               "math-tree: a delimited base compiles to one Inner atom")
        (check (not (svg-tex:field-empty-p (svg-tex:n-subscr n)))
               "math-tree: the subscript is attached, not dropped"))
      ;; 3. and it survives layout: the subscript must change the box
      (let* ((delim (svg-tex:make-delimited-tree (test-mchar-tree 0 40)
                                                 (test-mchar-tree 1 120)
                                                 (test-mchar-tree 0 41)))
             (plain (svg-tex:typeset-math-tree delim (svg-tex:make-env)))
             (subbed (svg-tex:typeset-math-tree
                      (svg-tex:make-subscript-tree delim (test-mchar-tree 0 50))
                      (svg-tex:make-env))))
        (check (or (> (svg-tex:n-depth subbed) (svg-tex:n-depth plain))
                   (> (svg-tex:n-height subbed) (svg-tex:n-height plain)))
               "math-tree: a subscript on \\left...\\right changes the box"))
      ;; 4. the math-builder's radical puts its index in the crook too
      (let ((mlist (svg-tex:with-math-builder (b)
                     (svg-tex:builder-add-radical
                      b (svg-tex:nl (svg-tex:ord-noad
                                     (svg-tex:make-math-char-field
                                      (svg-tex:make-mchar :family 1 :code 120))))
                      (svg-tex:nl (svg-tex:ord-noad
                                   (svg-tex:make-math-char-field
                                    (svg-tex:make-mchar :family 0 :code 51))))))))
        (check (eq :sub-mlist (svg-tex:field-type (svg-tex:n-index mlist)))
               "math-mode: the builder's \\sqrt[3] index is in N-INDEX")
        (check (svg-tex:field-empty-p (svg-tex:n-supscr mlist))
               "math-mode: the index is not also a superscript"))
      ;; 5. an ordinary tree still typesets
      (let ((box (svg-tex:typeset-math-tree
                  (svg-tex:make-fraction-tree (test-mchar-tree 1 120)
                                              (test-mchar-tree 1 121))
                  (svg-tex:make-env))))
        (check (plusp (svg-tex:n-width box))
               "typeset-math-tree lays an ordinary tree out")))
    (format t "~%~d passed, ~d failed~%" pass fail)
    (when (plusp fail) (error "svg-tex front-end tests failed"))))

(test-math-tree)