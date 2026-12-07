

### Lexical scratch

`<SP>` = *(non-linebreaking whitespaces or tab)*
`EXTRA-LABEL-CHARS` = *(maybe all punctuation minus `\`, paired/parens/quotes, `.`, ...)[^1]* 
`BARE-LABEL` = (`<XID_Start>`  | `EXTRA-LABEL-CHARS`) (`<XID_Continue>` | `EXTRA-LABEL-CHARS`)*
`LABEL` = `BARE-LABEL` | `DELIMITED-LABEL`
`KIND` = `LABEL`
`TRAIT` = `LABEL`
`ELEMENT-START` = `|` `KIND`? (`[` `VALUES-LIST` `]`)* (`(` `VALUES-LIST` `)`)? (`<SP>`* `.` `TRAIT`)*

---
[^1]: [[https://en.wikipedia.org/wiki/Template:Punctuation_marks_in_Unicode]]

---
### Semantic scratch

node: src-meta
node element:  kind? + keys* + args* + traits* + attributes* + sameline-child? + children*



