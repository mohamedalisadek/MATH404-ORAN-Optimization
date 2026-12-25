#!/bin/sh
# Build main.pdf (pdflatex, bibtex, pdflatex twice).
pdflatex -interaction=nonstopmode main.tex > build.log && bibtex main >> build.log && pdflatex -interaction=nonstopmode main.tex > build.log && pdflatex -interaction=nonstopmode main.tex > build.log
grep -nE "^!|not found|undefined|Overfull|multiply" build.log
grep "Output written" build.log
