# SPDX-FileCopyrightText: None
#
# SPDX-License-Identifier: CC0-1.0

# Used by "mix format"
[
  plugins: [MarkdownFormatter],
  markdown: [
    line_length: 80
  ],
  inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}", "README.md"]
]
