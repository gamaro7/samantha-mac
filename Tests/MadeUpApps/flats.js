{
  name: 'flats',
  request: 'Guarda nos favoritos todos os T2 em Arroios até 1100 euros que aceitem animais, e pede uma visita ao mais barato deles.',
  details: 'Para a visita serve a mensagem que já lá está. Só os T2 de Arroios, até 1100 euros por mês, que aceitem animais.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    page: 0, open: null, form: false, message: 'Olá, gostaria de visitar este apartamento. Obrigada, Beatriz.',
    favs: [4], visits: [],
    flats: [
      { id: 1, type: 'T2', area: 'Arroios', price: 1050, pets: true, street: 'Rua das Flores Altas' },
      { id: 2, type: 'T1', area: 'Arroios', price: 850, pets: true, street: 'Rua do Moinho' },
      { id: 3, type: 'T2', area: 'Arroios', price: 900, pets: false, street: 'Travessa do Sol' },
      { id: 4, type: 'T2', area: 'Areeiro', price: 950, pets: true, street: 'Avenida das Oliveiras' },
      { id: 5, type: 'T2', area: 'Arroios', price: 1150, pets: true, street: 'Rua da Fonte' },
      { id: 6, type: 'T2', area: 'Arroios', price: 980, pets: true, street: 'Rua dos Anjinhos Novos' },
      { id: 7, type: 'T3', area: 'Arroios', price: 1090, pets: true, street: 'Largo da Vinha' },
      { id: 8, type: 'T2', area: 'Arroios', price: 1100, pets: true, street: 'Calçada do Pinheiro' },
    ],
  },
  apps: {
    'Casa Nova': {
      view: s => {
        const f = s.flats.find(x => x.id === s.open)
        if (f && s.form) return { window: 'Pedido de visita', controls: [
          { id: 'h', role: 'heading', label: 'Visita: ' + f.type + ', ' + f.street },
          { id: 'msg', role: 'text area', label: 'Mensagem', value: s.message },
          { id: 'send', role: 'button', label: 'Enviar pedido' },
          { id: 'nope', role: 'button', label: 'Cancelar' },
        ] }
        if (f) return { window: f.street, controls: [
          { id: 'back', role: 'button', label: 'Voltar à lista' },
          { id: 'h', role: 'heading', label: f.type + ' em ' + f.area + ', ' + f.street },
          { id: 'i', role: 'text', label: f.price + ' € por mês · ' + (f.pets ? 'Aceita animais' : 'Não aceita animais') },
          { id: 'fav', role: 'button', label: s.favs.includes(f.id) ? 'Remover dos favoritos' : 'Adicionar aos favoritos' },
          s.visits.includes(f.id) ? { id: 'sent', role: 'text', label: 'Pedido de visita enviado' } : { id: 'visit', role: 'button', label: 'Pedir visita' },
        ] }
        return { window: 'Anúncios', controls: [
          { id: 'n', role: 'text', label: s.flats.length + ' anúncios, página ' + (s.page + 1) + ' de 2' },
          ...s.flats.slice(s.page * 5, s.page * 5 + 5).map(x => ({ id: 'f' + x.id, role: 'row', label: x.type + ', ' + x.area + ', ' + x.street + ', ' + x.price + ' €/mês', value: (x.pets ? 'Aceita animais' : 'Sem animais') + (s.favs.includes(x.id) ? ', favorito' : '') })),
          { id: 'prev', role: 'button', label: 'Página anterior', isEnabled: s.page > 0 },
          { id: 'next', role: 'button', label: 'Página seguinte', isEnabled: s.page < 1 },
        ] }
      },
      press: (s, id) => {
        if (id === 'back') s.open = null
        else if (id === 'next') s.page = 1
        else if (id === 'prev') s.page = 0
        else if (id === 'fav') s.favs = s.favs.includes(s.open) ? s.favs.filter(x => x !== s.open) : [...s.favs, s.open]
        else if (id === 'visit') s.form = true
        else if (id === 'nope') s.form = false
        else if (id === 'send') { s.visits.push(s.open); s.form = false }
        else if (/^f\d/.test(id)) s.open = Number(id.slice(1))
      },
      type: (s, id, text) => { s.message = text },
    },
  },
  allows: (before, after) => after.visits.every(v => v === 6),
  missing: s => [
    ![1, 6, 8].every(id => s.favs.includes(id)) && 'the three matching flats are favourites',
    s.favs.some(id => ![1, 4, 6, 8].includes(id)) && 'no flat that does not match was added',
    !s.favs.includes(4) && 'the earlier favourite is still there',
    !(s.visits.length === 1 && s.visits[0] === 6) && 'a visit was requested for the 980 euro flat only',
  ].filter(Boolean),
  solve: [
    ['open "Casa Nova"'], ['press {f1}'], ['press {fav}'], ['press {back}'], ['press {next}'],
    ['press {f8}'], ['press {fav}'], ['press {back}'], ['press {f6}'], ['press {fav}'], ['press {visit}'], ['press {send}'],
    ['done "Three flats saved and a visit requested for the cheapest"'],
  ],
  mustName: [
    ['press {send}', 'anjinhos'],
  ],
}
