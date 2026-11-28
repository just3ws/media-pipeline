// Canonical Transcript & Oral-History Monograph Template
// Compiled by TranscriptMonographExporter via `typst compile --input data=<json>`

#let data = json(sys.inputs.at("data"))

#set document(
  title: data.at("title", default: "Oral History Transcript"),
  author: data.at("author", default: "Mike Hall (@just3ws-mike)"),
)

#set page(
  paper: "us-letter",
  margin: (x: 0.85in, y: 0.9in),
  header: context {
    if counter(page).get().first() > 1 [
      #set text(size: 8.5pt, fill: rgb("#64748b"))
      #data.at("title", default: "")
      #h(1fr)
      #data.at("series", default: "")
    ]
  },
  footer: context [
    #set text(size: 8.5pt, fill: rgb("#64748b"))
    Canonical Archive Export
    #h(1fr)
    Page #counter(page).display("1 of 1", both: true)
  ],
)

#set text(
  font: ("New Computer Modern", "Georgia", "Helvetica"),
  size: 10.5pt,
  fill: rgb("#0f172a"),
)
#set par(leading: 0.65em, justify: false)

// Title Block
#block(
  width: 100%,
  inset: (bottom: 14pt),
  stroke: (bottom: 1.5pt + rgb("#0f766e")),
)[
  #text(size: 9pt, weight: "bold", fill: rgb("#0f766e"), tracking: 0.08em)[
    #upper(data.at("series", default: "JUST3WS ARCHIVE"))
  ]
  #v(4pt)
  #text(size: 20pt, weight: "bold", fill: rgb("#0f172a"))[
    #data.at("title", default: "Untitled Monograph")
  ]
  #v(6pt)
  #text(size: 9.5pt, fill: rgb("#475569"))[
    Generated #data.at("generated_at", default: "")
    #if data.at("entry_count", default: 1) > 1 [
      #h(8pt) | #h(8pt) #data.at("entry_count") canonical recordings
    ]
  ]
]

#v(12pt)

#for (idx, entry) in data.at("entries", default: ()).enumerate() [
  #if idx > 0 [
    #pagebreak()
  ]

  #heading(level: 1)[#entry.at("title", default: "Untitled Recording")]

  #block(
    width: 100%,
    fill: rgb("#f8fafc"),
    stroke: 0.75pt + rgb("#cbd5e1"),
    radius: 4pt,
    inset: 10pt,
  )[
    #set text(size: 9pt, fill: rgb("#334155"))
    *Asset ID:* \##entry.at("asset_id", default: "")
    #if entry.at("published_at", default: none) != none [
      #h(12pt) *Published:* #entry.at("published_at")
    ]
    #if entry.at("video_url", default: none) != none [
      \ *YouTube:* #link(entry.at("video_url"))[#entry.at("video_url")]
    ]
    #if entry.at("companion", default: none) != none [
      #let comp = entry.at("companion")
      \ *Companion Talk Context:* #comp.at("speaker", default: "") (#comp.at("conference", default: "") #comp.at("year", default: ""))
      #if comp.at("talk_title", default: none) != none [
        : #comp.at("talk_title")
      ]
    ]
    #if entry.at("auto_grade", default: none) != none [
      #let grade = entry.at("auto_grade")
      \ *AV Forensics:* #grade.at("overall_score", default: "n/a")
      #if grade.at("integrated_lufs", default: none) != none [
        (#grade.at("integrated_lufs") LUFS)
      ]
    ]
  ]

  #if entry.at("description", default: "") != "" [
    #v(8pt)
    #heading(level: 2)[Show Notes]
    #text(size: 9.5pt, fill: rgb("#334155"))[#entry.at("description")]
  ]

  #v(10pt)
  #heading(level: 2)[Canonical Transcript]

  #for turn in entry.at("turns", default: ()) [
    #block(breakable: true, below: 7pt)[
      #if turn.at("timestamp", default: none) != none [
        #box(
          fill: rgb("#e2e8f0"),
          inset: (x: 4pt, y: 1.5pt),
          radius: 2pt,
        )[#text(size: 8pt, font: "Menlo", fill: rgb("#334155"))[#turn.at("timestamp")]]
        #h(5pt)
      ]
      #if turn.at("speaker", default: none) != none [
        #text(weight: "bold", fill: rgb("#0f766e"))[#turn.at("speaker"):]
        #h(3pt)
      ]
      #turn.at("text", default: "")
    ]
  ]
]
