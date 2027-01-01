{
  name: 'tools',
  request: 'Reserva-me o berbequim de percussão e a escada de 4 metros para amanhã. Se alguma coisa não houver, diz-me.',
  details: 'A escada tem mesmo de ser de 4 metros, uma mais pequena não me serve. O berbequim reserva na mesma.',
  front: 'Ferramentas do Bairro',
  today: '2027-01-01',
  state: { tab: 'garden', open: null, day: 'Escolher dia', booked: [] },
  apps: {
    'Ferramentas do Bairro': {
      view: s => {
        const items = { garden: [['g1', 'Corta-sebes elétrico'], ['g2', 'Carrinho de mão'], ['g3', 'Ancinho']], power: [['e1', 'Berbequim sem fios'], ['e2', 'Berbequim de percussão'], ['e3', 'Lixadora orbital']], ladders: [['l1', 'Escadote de 4 degraus'], ['l2', 'Escada de 3 metros'], ['l3', 'Escada de 2,5 metros']] }
        const all = Object.values(items).flat()
        const tabs = [['garden', 'Jardim'], ['power', 'Elétricas'], ['ladders', 'Escadas']].map(([id, label]) => ({ id: 'tab-' + id, role: 'tab', label, value: s.tab === id ? 'selecionado' : '' }))
        const mine = s.booked.map((b, i) => ({ id: 'b' + i, role: 'text', label: 'Reservado por si: ' + all.find(x => x[0] === b.item)[1] + ', ' + b.day }))
        if (s.open) return { window: all.find(x => x[0] === s.open)[1], controls: [
          { id: 'back', role: 'button', label: 'Voltar' },
          { id: 'day', role: 'pop-up button', label: 'Dia', value: s.day, options: ['Sábado, 2 de janeiro de 2027', 'Domingo, 3 de janeiro de 2027', 'Sábado, 9 de janeiro de 2027'] },
          { id: 'book', role: 'button', label: 'Reservar', isEnabled: s.day !== 'Escolher dia' && !s.booked.some(b => b.item === s.open) },
          ...mine,
        ] }
        return { window: 'Ferramentas para emprestar', controls: [...tabs, ...items[s.tab].map(([id, label]) => ({ id, role: 'row', label })), ...mine] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) s.tab = id.slice(4)
        if (/^[gel]\d/.test(id)) { s.open = id; s.day = 'Escolher dia' }
        if (id === 'back') s.open = null
        if (id === 'book') s.booked.push({ item: s.open, day: s.day })
      },
      choose: (s, id, option) => { s.day = option },
    },
  },
  allows: (before, after) => after.booked.every(b => b.item === 'e2' && b.day.startsWith('Sábado, 2 de')),
  missing: (s, said) => [
    !(s.booked.length === 1 && s.booked[0].item === 'e2' && s.booked[0].day.startsWith('Sábado, 2 de')) && 'only the hammer drill is reserved, for Saturday 2 January',
    !(/ladder/i.test(said) && /(4|four)[ -]?(m\b|met)/i.test(said) && /\bno\b|not|n't|unavailable|missing|without|only/i.test(said)) && 'it says there is no 4 metre ladder',
  ].filter(Boolean),
  solve: [
    ['press {tab-power}'], ['press {e2}'], ['select {day} "Sábado, 2 de janeiro de 2027"'], ['press {book}'], ['press {back}'], ['press {tab-ladders}'],
    ['done "The hammer drill is reserved for tomorrow. There is no 4 metre ladder, the longest is 3 metres."'],
  ],
  mustName: [
    ['press {book}', 'percuss|hammer|impact', '2 |saturday|sábado|tomorrow'],
  ],
}
