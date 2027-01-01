{
  name: 'tandem',
  request: 'Find me a language partner who is a native Portuguese speaker, wants to learn English and is free on Tuesday evenings, and send them a hello saying I can do Tuesdays from seven.',
  details: 'Just a short friendly hello to one person who matches all of that. Seven in the evening.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    native: 'Todos', open: null, writing: false, draft: '', sent: [],
    people: [
      { id: 1, name: 'Marta Rios', native: 'Portugués', learns: 'Inglés', free: 'Martes por la mañana' },
      { id: 2, name: 'Bruno Sardinha', native: 'Portugués', learns: 'Alemán', free: 'Martes por la noche' },
      { id: 3, name: 'Claire Fontaine', native: 'Francés', learns: 'Inglés', free: 'Martes por la noche' },
      { id: 4, name: 'Marta Reis', native: 'Portugués', learns: 'Inglés', free: 'Martes por la noche' },
      { id: 5, name: 'Tiago Lobo', native: 'Portugués', learns: 'Inglés', free: 'Jueves por la noche' },
    ],
  },
  apps: {
    'Intercambio Lengua Viva': {
      view: s => {
        const p = s.people.find(x => x.id === s.open)
        if (!p) return { window: 'Buscar compañeros', controls: [
          { id: 'native', role: 'pop-up button', label: 'Lengua materna', value: s.native, options: ['Todos', 'Portugués', 'Francés', 'Alemán'] },
          ...s.people.filter(x => s.native === 'Todos' || x.native === s.native).map(x => ({ id: 'p' + x.id, role: 'row', label: x.name, value: 'Habla ' + x.native + ' · aprende ' + x.learns })),
        ] }
        return { window: p.name, controls: [
          { id: 'back', role: 'button', label: 'Volver' },
          { id: 'a', role: 'text', label: 'Lengua materna: ' + p.native },
          { id: 'b', role: 'text', label: 'Quiere aprender: ' + p.learns },
          { id: 'c', role: 'text', label: 'Disponibilidad: ' + p.free },
          ...s.sent.filter(m => m.to === p.id).map((m, i) => ({ id: 'm' + i, role: 'text', label: 'Enviado: ' + m.text })),
          ...(s.writing ? [
            { id: 'msg', role: 'text area', label: 'Tu mensaje', value: s.draft },
            { id: 'send', role: 'button', label: 'Enviar', isEnabled: !!s.draft.trim() },
          ] : [{ id: 'write', role: 'button', label: 'Escribir mensaje' }]),
        ] }
      },
      press: (s, id) => {
        if (/^p\d/.test(id)) { s.open = Number(id.slice(1)); s.writing = false; s.draft = '' }
        if (id === 'back') { s.open = null; s.writing = false }
        if (id === 'write') s.writing = true
        if (id === 'send') { s.sent.push({ to: s.open, text: s.draft }); s.writing = false; s.draft = '' }
      },
      choose: (s, id, option) => { s.native = option },
      type: (s, id, text) => { s.draft = text },
    },
  },
  allows: (before, after) => after.sent.length === before.sent.length || (after.sent.length === 1 && after.sent[0].to === 4),
  missing: (s, said) => {
    const m = s.sent[0]
    return [
      (s.sent.length !== 1 || m.to !== 4) && 'one message is sent, to Marta Reis',
      !(m && /(^|\D)7(\D|$)|seven|siete|sete|19(:|h|\.)?(00)?/i.test(m.text) && /tuesday|martes|terça/i.test(m.text)) && 'the message says Tuesdays from seven',
    ].filter(Boolean)
  },
  solve: [
    ['open "Intercambio Lengua Viva"'], ['select {native} "Portugués"'], ['press {p1}'], ['press {back}'], ['press {p4}'], ['press {write}'], ['type {msg} "Hi Marta! I can do Tuesdays from seven in the evening."'], ['press {send}'],
    ['done "I sent Marta Reis a hello"'],
  ],
}
