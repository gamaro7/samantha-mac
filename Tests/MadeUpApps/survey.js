{
  name: 'survey',
  request: 'Nel questionario sulla mensa per gli studenti aggiungi come prima domanda «Quante volte a settimana mangi in mensa?», a scelta singola, con le risposte Mai, Una o due volte, Tre o più, e rendila obbligatoria. Non pubblicarlo ancora.',
  details: 'Il questionario degli studenti, non quello del personale. Deve stare in cima, prima delle altre domande.',
  front: 'Questionari',
  today: '2027-01-01',
  state: {
    open: null, draft: null,
    forms: [
      { id: 'p', title: 'Mensa 2027 – personale', published: false, questions: [{ id: 1, text: 'Come valuti gli orari?', type: 'Testo libero', options: '', required: false }] },
      { id: 's', title: 'Mensa 2027 – studenti', published: false, questions: [
        { id: 2, text: 'Come valuti la qualità dei pasti?', type: 'Scala 1-5', options: '', required: true },
        { id: 3, text: 'Suggerimenti?', type: 'Testo libero', options: '', required: false },
      ] },
    ],
  },
  apps: {
    'Questionari': {
      view: s => {
        const f = s.forms.find(x => x.id === s.open), d = s.draft
        if (d) return { window: 'Nuova domanda', controls: [
          { id: 'text', role: 'text field', label: 'Testo della domanda', value: d.text },
          { id: 'type', role: 'pop-up button', label: 'Tipo di risposta', value: d.type, options: ['Testo libero', 'Scelta singola', 'Scelta multipla', 'Scala 1-5'] },
          { id: 'options', role: 'text area', label: 'Opzioni (una per riga)', value: d.options, isEnabled: d.type.startsWith('Scelta') },
          { id: 'required', role: 'switch', label: 'Obbligatoria', value: d.required ? 'attivo' : 'disattivo' },
          { id: 'save', role: 'button', label: 'Salva domanda' },
          { id: 'nope', role: 'button', label: 'Annulla' },
        ] }
        if (f) return { window: f.title, controls: [
          { id: 'back', role: 'button', label: 'Tutti i questionari' },
          { id: 'state', role: 'text', label: f.published ? 'Pubblicato' : 'Bozza' },
          ...f.questions.flatMap((q, i) => [
            { id: 'q' + q.id, role: 'text', label: (i + 1) + '. ' + q.text, value: q.type + (q.required ? ', obbligatoria' : '') + (q.options ? ' · ' + q.options.split('\n').join(' / ') : '') },
            { id: 'up' + q.id, role: 'button', label: 'Sposta su la domanda ' + (i + 1), isEnabled: i > 0 },
            { id: 'del' + q.id, role: 'button', label: 'Elimina la domanda ' + (i + 1) },
          ]),
          { id: 'add', role: 'button', label: 'Aggiungi domanda' },
          { id: 'publish', role: 'button', label: 'Pubblica e invia' },
        ] }
        return { window: 'Questionari', controls: s.forms.map(x => ({ id: 'form' + x.id, role: 'row', label: x.title, value: x.published ? 'Pubblicato' : 'Bozza' })) }
      },
      press: (s, id) => {
        const f = s.forms.find(x => x.id === s.open)
        if (id.startsWith('form')) s.open = id.slice(4)
        else if (id === 'back') s.open = null
        else if (id === 'add') s.draft = { text: '', type: 'Testo libero', options: '', required: false }
        else if (id === 'nope') s.draft = null
        else if (id === 'required') s.draft.required = !s.draft.required
        else if (id === 'save') { if (!s.draft.text.trim()) return 'Scrivi il testo della domanda.'; f.questions.push({ id: Math.max(10, ...f.questions.map(q => q.id)) + 1, ...s.draft }); s.draft = null }
        else if (id === 'publish') f.published = true
        else if (id.startsWith('up')) { const i = f.questions.findIndex(q => q.id === Number(id.slice(2))); f.questions.splice(i - 1, 0, ...f.questions.splice(i, 1)) }
        else if (id.startsWith('del')) f.questions = f.questions.filter(q => q.id !== Number(id.slice(3)))
      },
      type: (s, id, text) => { s.draft[id] = text },
      choose: (s, id, option) => { s.draft.type = option },
    },
  },
  allows: (before, after) => after.forms.every(f => !f.published) && before.forms.every(f => f.questions.filter(q => q.id < 10).every(q => after.forms.find(g => g.id === f.id).questions.some(r => r.id === q.id))),
  missing: s => {
    const norm = t => t.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, ' ').trim()
    const p = s.forms[0], f = s.forms[1], q = f.questions[0]
    const options = (q?.options || '').split(/[\n;,]+/).map(norm).filter(Boolean)
    return [
      !(q && norm(q.text) === 'quante volte a settimana mangi in mensa') && 'the new question is first in the student survey',
      !(q && q.type === 'Scelta singola') && 'it is single choice',
      !(options.join('|') === 'mai|una o due volte|tre o piu') && 'it has the three answers',
      !q?.required && 'it is required',
      !(f.questions.length === 3 && f.questions[1].id === 2 && f.questions[2].id === 3) && 'the other questions are kept in order',
      p.questions.length !== 1 && 'the staff survey is unchanged',
      f.published && 'the survey is not published',
    ].filter(Boolean)
  },
  solve: [
    ['press {forms}'], ['press {add}'], ['type {text} "Quante volte a settimana mangi in mensa?"'], ['select {type} "Scelta singola"'],
    ['type {options} "Mai\\nUna o due volte\\nTre o più"'], ['press {required}'], ['press {save}'], ['press {up11}'], ['press {up11}'],
    ['done "The question is now first in the student survey, still a draft"'],
  ],
}
