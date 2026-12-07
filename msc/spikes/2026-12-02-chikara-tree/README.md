# Udon's tree written once, and Alloy and OCaml generated from it

*To Joseph, and to whoever looks here next. Written 2026-12-02 by a Claude Fable 5.2 session, on his go-ahead, as a first concrete test of what the modeling language with the working name Chikara would have to be able to say. It is a throwaway: a notation made up for one model and two small generators. It decides nothing about Chikara's syntax or about Udon. It contains no Udon spellings. It began as a description of exactly what `spec/alloy-def/` states. The same day, at his direction, it became one model with the root in it and no partial, and gained four kinds of value (nil, int, float, bool). Where the structure has a gap, the description carries the gap. Nothing in `spec/` was changed.*

## What is here

| File | What it is |
|---|---|
| `tree.model.kdl` | The structure, written once: node; simple node (text, nil, int, float, bool); complex node (element, attribute); and the root, which is the element every text is read into |
| `model.rb` | Reads the description |
| `lower_alloy.rb` | Prints Alloy 6 from them |
| `lower_ocaml.rb` | Prints OCaml types from them |
| `compare.rb` | Six tests, below |

Run `ruby compare.rb`. It needs `ocaml` and the same Java and Alloy jar as `spec/alloy-def/verify.rb`.

## The notation

| Word | Means |
|---|---|
| `type "Name"` | A type of value, compared by what it is. `int`, `float`, `bool` and `string` are built in; a `type` line declares one more, about which only sameness is known |
| `constant "RootKind" of="Kind"` | One designated value of such a type |
| `kind "Element" is="ComplexNode"` | A kind of thing that has a place in the tree; `is` names the kind it is a case of |
| `only-cases=#true` | Nothing is of this kind except by being one of its cases |
| `alone="never"`, `"may"`, `"always"` | Whether a thing of this kind can be at the top with nothing holding it |
| `carries="int"` | The one value a thing of this kind has |
| `has "kind" "Kind" count="{0,1}"` | A plain field. The count is {least, most}, with N for any number, as the address theory's definitions write it |
| `holds "attributes" "Attribute" by="Name"` | Containment under a key: at most one per key, in no order |
| `holds "children" "Element" "SimpleNode" in-order=#true each="ChildNode"` | Containment in order, any number. `each` names one of the things held, when more than one kind can be |
| `exactly-when within="Element" field="kind" equals="RootKind"` | A kind an element belongs to exactly when a field has a given value |
| `gap "…"` | Something known to be missing; carried into the output as a comment |

Any model with a `holds` gets, without being asked: what is directly inside a thing (`inside`), the things with nothing above them (`tops`), a thing with everything under it (`branch`), the key a thing is held under (`nameOf`, named from the key's type), and the rule that nothing is inside itself.

## What `compare.rb` reported on 2026-12-02

Nothing failed. The hand-written Alloy still has the partial, so it is compared only where the two describe the same thing.

- **A.** Of the spec's own 3 checks and 10 examples, the 11 that do not mention the partial give the same verdicts against the generated Alloy. (`ast[r]` in one of them is read as `branch[r]`, which is all it was.) The 2 that are about the partial are set aside.
- **B.** 14 of the 16 hand-written `sig` and `fun` declarations are generated character for character. The other two are the partial and `ast`, dropped on purpose. Four are new, for the value kinds.
- **C.** The generated rules and the hand-written `fact`s are equivalent: Alloy finds no world where one holds and the other does not, up to 6 of each thing and sequences of 3.
- **D.** With a root where the partial was: every top is an element; every node is a top or under exactly one; his example of 2026-11-24 is admitted under a root; two roots can stand side by side.
- **E.** The value kinds: an attribute holding an int and then a bool, one holding nil, one holding a float, and a root with an attribute holding true (which is what a trait desugars to) are each admitted; a value is never at the top on its own.
- **F.** The generated OCaml compiles, and the same example can be built as a value of it under a root, with `b => 909` as an int.

How much to make of B: little. The generator was written with the hand-written file open. A and C are about meaning and are worth more. The comparison can fail: an earlier run with one word changed in the description reported 7 differences.

## What came out of it

- **No rule had to be written as a formula.** The hand-written model's five lines of `fact` are three `alone` declarations, one consequence of `holds`, and one `exactly-when`. One small model; not to be generalized.
- **Values and things are different, and the notation needed both.** A name, an element-kind and an int are values, compared by what they are. A node has a place. Adding int, float and bool is what forced the first version's "token" to become "type".
- **Each target keeps what it can say and drops the rest.**
  - Alloy has no use for a float or a string, so those two `carries` become a comment there. It does use the int and the bool.
  - OCaml cannot say `alone`. A value in OCaml sits where it is written, so "exactly one holder" and "nothing is inside itself" hold by construction, and "a root is never held" is not sayable at all. It is stated in a comment.
- **One place a target's own rules showed through.** `Int` is Alloy's own name, so the kind `Int` is emitted there as `IntNode`.
- **What is said once in the description is generated once.** Attributes and children are declared on the complex node. In OCaml that is one record, `complex_node`; an attribute is that record under another name, and an element is its kind plus that record. An earlier version generated a separate, identical record for each, and OCaml then needed every value to say which one it was.
- **The pair "an element or a simple node" needed a name.** OCaml cannot hold a list of two kinds of thing without one. It is `ChildNode` in the description (`child_node` in OCaml), Joseph's choice of word. The older canonical outline called it «item».

## What this did not do, or left open

- **Where the new values may appear.** As described, nil, int, float and bool can be wherever a simple node can, which includes an element's children. Whether they should be allowed only under an attribute is carried as a gap; it is his to say.
- **Text now `carries="string"`**, so that OCaml has something to put in it. The Alloy statement says its content is "left out".
- **The checks and examples are still hand-written Alloy.** They are instances of particular trees, and writing those down needs the kernel form.
- **How a root says which sort it is** (a file, a partial, a logical one, a result). He described it as a trait, which desugars to an attribute holding true. The structure admits that (test E), and the names of the sorts are not in the model, since they are spellings. Carried as a gap.
- **An element with nothing above it that is not a root** is still admitted (`alone="may"`). With a root on every text, that can only be a branch taken out on its own.
- **The generated OCaml was not compared with `spec/def/AST.md`**, which is older and shaped differently (an attribute there has values and no attributes of its own).
- **The words are mine**, and nothing here was checked by another mind.
