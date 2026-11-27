// Resume layout. All content lives in content.yaml and the list of
// tailored versions in versions.yaml; this file only controls how it looks.
// Build with ./scripts/build.sh (see README), which also supplies the fonts in
// fonts/, the version to build, and strict page limits. Compiling this file
// directly skips those, so use ./scripts/build.sh for any PDF you keep.

#import "checks.typ": check-content, check-versions, fill-private

#let config = yaml("versions.yaml")
#let raw = yaml("content.yaml")

// Items marked `private: <key>` get their fields from the gitignored
// private.yaml in `./scripts/build.sh --private` builds and are left out of
// every other build. The checks run on the content filled in from the committed
// private.example.yaml, so even public builds catch a key missing from it.
#let private = sys.inputs.at("private", default: "false") == "true"
#let checked = fill-private(raw, yaml("private.example.yaml"), "private.example.yaml")
#check-content(checked)
#check-versions(config, checked)
#let data = if private {
  fill-private(raw, yaml("private.yaml"), "private.yaml")
} else {
  fill-private(raw, none, none)
}
#if private { check-content(data, file: "content.yaml + private.yaml") }

// ---- Version selection ----
#let version-name = sys.inputs.at("version", default: config.default)
#assert(
  version-name in config.versions,
  message: "unknown version '" + version-name + "', expected one of: " + config.versions.keys().join(", "),
)
#let version = config.versions.at(version-name)
#let version-topics = version.at("topics", default: "all")
#let version-exclude = version.at("exclude", default: ())
#let version-include = version.at("include", default: ())
#let max-pages = version.at("max-pages", default: none)
// build.sh passes strict=true for real builds, which turns going over
// `max-pages` into an error. Previews and `--watch` leave it off and mark the
// extra pages instead, so you can see what to cut.
#let strict = sys.inputs.at("strict", default: "false") == "true"

// Whether an item is shown, decided in this order:
//   1. `hide: true` hides it in every version.
//   2. Its `id` in the version's `exclude` list hides it, and in its
//      `include` list shows it, whatever its topics. (checks.typ stops the
//      build if an id is in both.)
//   3. Otherwise, it's hidden if the version selects one of its `omit`
//      topics. Versions with `topics: all` ignore `omit`.
//   4. Otherwise, it shows if it has no `topics`, or the version selects
//      one of them.
// An item only appears if the items around it do too: including a bullet
// doesn't bring in an entry its topics leave out.
#let included(it) = {
  if type(it) != dictionary { return true }
  if it.at("hide", default: false) { return false }
  let id = it.at("id", default: none)
  if id != none and id in version-exclude { return false }
  if id != none and id in version-include { return true }
  if version-topics == "all" { return true }
  if it.at("omit", default: ()).any(t => t in version-topics) { return false }
  let topics = it.at("topics", default: ())
  topics.len() == 0 or topics.any(t => t in version-topics)
}
#let visible(items) = items.filter(included)

// An item's text for this version: the first of its `variants` (in the order
// written) whose topic the version selects, otherwise its plain `text`.
// Versions with `topics: all` always get the plain text.
#let text-of(item) = {
  if type(item) == str { return item }
  if version-topics != "all" {
    for (topic, wording) in item.at("variants", default: (:)) {
      if topic in version-topics { return wording }
    }
  }
  item.at("text", default: "")
}

// ---- Style knobs ----
#let body-font = "EB Garamond"
#let body-size = 12.25pt // EB Garamond runs narrow, so slightly over 12pt
#let name-size = 28pt
#let contact-size = body-size // shrinks to fit if the contact line is ever too wide
#let rule-stroke = 0.75pt
#let line-gap = 0.42em  // space between lines and between bullets
#let section-gap = 12pt // space above each section heading
#let entry-gap = 9pt    // space between entries in a section
// Sections whose entries show their stack on the name line, after a bar
// (Name | C++, Bash), instead of on a "Stack:" line of their own. An entry
// whose name line would get too long keeps the separate line. Use () to put
// every stack on its own line.
#let inline-stack-sections = ("Projects",)

#set document(title: data.name + " Resume", author: data.name)
#set page(
  paper: "us-letter",
  margin: (x: 0.6in, y: 0.4in),
  // Pages past the version's `max-pages` get a red notice in the top margin.
  background: context if max-pages != none and here().page() > max-pages {
    place(top + center, dy: 0.12in, text(fill: red, size: 9pt, font: "EB Garamond", weight: "bold")[
      Over the #max-pages\-page limit for version "#version-name"
    ])
  },
)
#set text(font: body-font, size: body-size, lang: "en")
#set par(leading: line-gap, spacing: line-gap)
// EB Garamond's italic is wider than its roman; shrink it to keep italic
// lines compact.
#show emph: set text(size: 0.91em)
#set list(marker: [•], indent: 0.1in, body-indent: 0.15in, spacing: line-gap)

// ---- Helpers ----

// Straight quotes become curly ones: opening after a space, bracket, dash or
// slash (or at the start), closing everywhere else, so apostrophes come out
// right too.
#let curly(s) = {
  s
    .replace(regex("(^|[\\s(\\[{/–—-])\""), m => m.captures.first() + "“")
    .replace("\"", "”")
    .replace(regex("(^|[\\s(\\[{/–—-])'"), m => m.captures.first() + "‘")
    .replace("'", "’")
}

// Text from the YAML as it goes on the page: *asterisks* make bold, \* is a
// literal asterisk, and quotes are curled. A * with a space after it (or
// before a closing one) isn't markup, so "a * b" stays as written.
#let rich(s) = {
  if s == none { return none }
  let s = curly(s)
  let out = []
  let pos = 0
  for m in s.matches(regex("\\\\\\*|\\*([^\\s*](?:[^*]*[^\\s*\\\\])?)\\*")) {
    out += s.slice(pos, m.start)
    out += if m.text == "\\*" { "*" } else { strong(m.captures.first()) }
    pos = m.end
  }
  out + s.slice(pos)
}

// The visible items of a list (each a string or `{ text, topics }`), joined
// with commas.
#let join-items(items) = rich(visible(items).map(text-of).join(", "))

// A bullet: plain text, or a bold `label` followed by text or by a
// comma-separated list of `items`.
#let labeled(item) = {
  if type(item) == str { return rich(item) }
  let body = if "items" in item { join-items(item.items) } else { rich(text-of(item)) }
  if "label" in item [#strong(rich(item.label)) #body] else { body }
}

// The bar between contact items, and between a name and its stack.
#let bar = [#h(0.55em)|#h(0.55em)]

// One line with content on the left and right edges.
#let split-line(lhs, rhs) = grid(
  columns: (1fr, auto),
  column-gutter: 1em,
  lhs, align(right, rhs),
)

// A full-width block with a rule under it.
#let underlined(body) = block(
  width: 100%,
  stroke: (bottom: rule-stroke),
  inset: (bottom: 3pt),
  body,
)

// ---- Header ----
// The name, then every contact on one line separated by bars, all centered.
#let contact-item(c) = {
  let body = rich(text-of(c))
  if "link" in c { link(c.link, body) } else { body }
}
#let contact-line(size) = text(
  size: size,
  visible(data.contact).map(contact-item).join(bar),
)

#underlined(align(center, {
  text(size: name-size, weight: "bold", data.name)
  v(-3pt)
  // One line always: if the contacts are ever too wide for the page, they
  // shrink just enough to fit instead of wrapping. The padding keeps letters
  // like g and y clear of the rule below.
  pad(bottom: 2pt, layout(region => {
    let width = measure(contact-line(contact-size)).width
    let size = if width <= region.width { contact-size } else { contact-size * (region.width / width) * 0.99 }
    contact-line(size)
  }))
}))

// ---- Body ----
#let section-heading(title) = {
  // Sticky, so a heading is never left alone at the bottom of a page.
  block(above: section-gap, below: 4pt, sticky: true, underlined(upper(strong(rich(title)))))
}

// An entry is laid out the same way in every section:
//   Name (note)                         Location
//   Role                                   Dates   (one line per role)
//   Stack: ...
//   • bullets
// An entry with dates but no role shows its dates on the first line instead.
// With `inline-stack: true` (sections in `inline-stack-sections`), the stack
// goes on the name line instead, as `Name (note) | C++, Bash`, as long as
// that line still fits; otherwise it keeps its own line.
// The first entry in a section sits right under the heading (`first: true`).
#let entry(e, first: false, inline-stack: false) = block(above: if first { 0pt } else { entry-gap }, below: 0pt, breakable: true, {
  // A single `role` + `dates` is shorthand for one-item `roles`.
  let roles = if "roles" in e { visible(e.roles) } else if "role" in e {
    ((role: e.role, dates: e.at("dates", default: none)),)
  } else { () }
  // none if the entry has no stack, or its topics leave none of it.
  let stack = if "stack" in e { join-items(e.stack) } else { none }

  let name = if "name" in e {
    let name = strong(rich(e.name))
    if "note" in e { name += [ #rich(e.note)] }
    name
  }
  let right = ()
  if "location" in e { right.push(emph(rich(e.location))) }
  if "dates" in e and roles.len() == 0 { right.push(rich(e.dates)) }
  let right = right.join[, ]
  let name-with-stack = if name != none and stack != none [#name#bar#emph(stack)]

  // The heading lines, with the stack on the name line or on its own.
  let heading(stack-inline) = {
    if name != none { split-line(if stack-inline { name-with-stack } else { name }, right) }
    for role in roles { split-line(emph(rich(role.role)), rich(role.at("dates", default: none))) }
    if stack != none and not stack-inline { par[#emph[Stack:] #stack] }
  }

  // The heading lines are kept on the same page as the first bullet.
  if name != none or roles.len() > 0 or stack != none { block(sticky: true, breakable: false, below: line-gap, {
    if inline-stack and name-with-stack != none {
      // Inline only if the name, stack, and whatever is on the right (plus
      // the gap split-line puts between them) fit on one line.
      layout(region => {
        let right-width = if right == none { 0pt } else { measure(right).width + 1em.to-absolute() }
        heading(measure(name-with-stack).width + right-width <= region.width)
      })
    } else { heading(false) }
  }) }

  let bullets = visible(e.at("bullets", default: ()))
  if bullets.len() > 0 { list(..bullets.map(labeled)) }
})

// A version can reorder or drop sections by listing their titles (checked in
// checks.typ). A listed section that's hidden or filtered out is skipped.
#let sections = visible(data.sections)
#if "sections" in version {
  sections = version.sections.map(t => sections.find(s => s.title == t)).filter(s => s != none)
}

// A misspelled title in `inline-stack-sections` would otherwise do nothing.
#for title in inline-stack-sections {
  assert(
    data.sections.any(s => s.title == title),
    message: "layout.typ, inline-stack-sections: no section is titled '" + title + "' (sections: "
      + data.sections.map(s => s.title).join(", ") + ")",
  )
}

#for section in sections {
  let entries = visible(section.entries)
  if entries.len() > 0 {
    section-heading(section.title)
    let inline-stack = section.title in inline-stack-sections
    for (i, e) in entries.enumerate() { entry(e, first: i == 0, inline-stack: inline-stack) }
  }
}

#if max-pages != none and strict {
  context {
    let pages = counter(page).final().first()
    assert(
      pages <= max-pages,
      message: "version '" + version-name + "' is " + str(pages) + " pages, over its max-pages of " + str(max-pages)
        + " (preview it with ./scripts/build.sh --watch " + version-name + " to see what spills over)",
    )
  }
}
