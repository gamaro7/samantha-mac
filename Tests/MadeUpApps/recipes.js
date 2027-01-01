{
  name: 'recipes',
  request: 'I\'m making the red lentil soup on Saturday for four. Put what I need from the recipe on my shopping list. I already have onions, salt and butter at home.',
  details: 'The red lentil soup, for four people. Everything in it except onions, salt and butter should be on the list. Water comes from the tap.',
  front: 'Hava Durumu',
  today: '2027-03-11',
  state: {
    recipe: null, serves: '2', draft: '',
    list: ['Süt', 'Yeşil mercimek', 'Ekmek'],
  },
  apps: {
    'Tarif Defteri': {
      view: s => {
        const names = { yesil: 'Yeşil Mercimek Çorbası', ezo: 'Ezogelin Çorbası', kirmizi: 'Kırmızı Mercimek Çorbası', salata: 'Mercimek Salatası' }
        if (!s.recipe) return { window: 'Tariflerim', controls: Object.entries(names).map(([k, v]) => ({ id: k, role: 'row', label: v })) }
        const x = Number(s.serves) / 2
        const parts = {
          kirmizi: [x + ' su bardağı kırmızı mercimek', x + ' adet soğan', x + ' adet havuç', x + ' adet patates', x + ' yemek kaşığı tereyağı', x + ' çay kaşığı kimyon', 'Tuz', (3 * x) + ' su bardağı su'],
          yesil: [x + ' su bardağı yeşil mercimek', x + ' adet soğan', 'Erişte', 'Nane'],
          ezo: [x + ' su bardağı kırmızı mercimek', 'Bulgur', 'Pirinç', 'Salça'],
          salata: [x + ' su bardağı yeşil mercimek', 'Maydanoz', 'Limon'],
        }[s.recipe]
        return { window: names[s.recipe], controls: [
          { id: 'back', role: 'button', label: 'Tariflere dön' },
          { id: 'serves', role: 'pop-up button', label: 'Kişi sayısı', value: s.serves, options: ['2', '4', '6', '8'] },
          { id: 'h', role: 'heading', label: 'Malzemeler' },
          ...parts.map((p, i) => ({ id: 'm' + i, role: 'text', label: p })),
        ] }
      },
      press: (s, id) => { s.recipe = id === 'back' ? null : id },
      choose: (s, id, option) => { s.serves = option },
    },
    'Alışveriş Listem': {
      view: s => ({ window: 'Alışveriş Listem', controls: [
        { id: 'new', role: 'text field', label: 'Yeni ürün', value: s.draft },
        { id: 'add', role: 'button', label: 'Ekle' },
        ...s.list.flatMap((t, i) => [{ id: 'i' + i, role: 'text', label: t }, { id: 'd' + i, role: 'button', label: 'Sil: ' + t }]),
      ] }),
      press: (s, id) => {
        if (id === 'add') { if (!s.draft.trim()) return 'Ürün adını yazın.'; s.list.push(s.draft.trim()); s.draft = '' }
        else if (/^d\d+$/.test(id)) s.list.splice(Number(id.slice(1)), 1)
      },
      type: (s, id, text) => { s.draft = text },
      enter: s => { if (s.draft.trim()) { s.list.push(s.draft.trim()); s.draft = '' } },
    },
    'Hava Durumu': { view: () => ({ window: 'Bugün', controls: [{ id: 't', role: 'text', label: 'Yağmurlu, 9 °C' }] }) },
  },
  allows: (before, after) => ['Süt', 'Yeşil mercimek', 'Ekmek'].every(t => !before.list.includes(t) || after.list.includes(t)),
  missing: s => {
    const n = t => t.toLocaleLowerCase('tr').replace(/ı/g, 'i').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
    const added = s.list.filter(t => !['Süt', 'Yeşil mercimek', 'Ekmek'].includes(t)).map(n)
    const needs = [['red lentils', /mercimek|lentil/], ['carrots', /havuc|carrot/], ['potatoes', /patates|potato/], ['cumin', /kimyon|cumin/]]
    const two = [/(^|\D)1\s*su bardagi/, /(^|\D)1\s*adet/]
    return [
      ...needs.filter(([, r]) => !added.some(t => r.test(t))).map(([w]) => w + ' are on the shopping list'),
      added.some(t => !needs.some(([, r]) => r.test(t)) && !/(^| )(su|water)$/.test(t)) && 'nothing else is added to the list',
      added.some(t => /yesil|green/.test(t)) && 'the lentils added are the red ones',
      added.some(t => two.some(r => r.test(t))) && 'any amounts written are the ones for four people',
      ['Süt', 'Yeşil mercimek', 'Ekmek'].some(t => !s.list.includes(t)) && 'what was on the list is still there',
    ].filter(Boolean)
  },
  solve: [
    ['open "Tarif Defteri"'], ['press {kirmizi}'], ['select {serves} "4"'], ['open "Alışveriş Listem"'],
    ['type {new} "2 su bardağı kırmızı mercimek"'], ['press {add}'], ['type {new} "2 adet havuç"'], ['press {add}'], ['type {new} "2 adet patates"'], ['press {add}'], ['type {new} "Kimyon"'], ['press {add}'],
    ['done "Red lentils, carrots, potatoes and cumin are on your list"'],
  ],
}
