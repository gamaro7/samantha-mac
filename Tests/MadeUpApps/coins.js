{
  name: 'coins',
  request: 'Yesterday I bought the 1952 silver dirham from the dealer’s list, at the price shown there. Add it to my coin collection and take it off my wish list.',
  details: 'The whole dirham in silver from 1952, not the half one. I paid the listed price.',
  front: 'سوق العملات',
  today: '2027-01-01',
  state: {
    tab: 'mine', form: null, sel: null,
    coins: [{ name: 'درهم فضة', year: '1925', metal: 'فضة', price: '400', date: '12/03/2026' }],
    wish: [{ id: 1, label: 'درهم فضة 1952' }, { id: 2, label: 'درهم فضة 1957' }, { id: 3, label: 'نصف درهم فضة 1952' }],
  },
  apps: {
    'سوق العملات': {
      view: s => ({ window: 'قائمة التاجر', controls: [
        { id: 'd1', role: 'text', label: 'نصف درهم فضة · 1952 · السعر 120' },
        { id: 'd2', role: 'text', label: 'درهم نحاس · 1952 · السعر 35' },
        { id: 'd3', role: 'text', label: 'درهم فضة · 1952 · السعر 260' },
        { id: 'd4', role: 'text', label: 'درهم فضة · 1925 · السعر 410' },
      ] }),
      press: () => {},
    },
    'مجموعتي': {
      view: s => {
        const tabs = [
          { id: 'tab-mine', role: 'tab', label: 'المجموعة', value: s.tab === 'mine' ? 'محدد' : '' },
          { id: 'tab-wish', role: 'tab', label: 'قائمة الأمنيات', value: s.tab === 'wish' ? 'محدد' : '' },
        ]
        if (s.tab === 'wish') return { window: 'قائمة الأمنيات', controls: [...tabs,
          ...s.wish.map(w => ({ id: 'w' + w.id, role: 'row', label: w.label, value: s.sel === w.id ? 'محدد' : '' })),
          { id: 'remove', role: 'button', label: 'إزالة من القائمة', isEnabled: s.sel !== null },
        ] }
        const f = s.form
        if (!f) return { window: 'مجموعتي', controls: [...tabs,
          { id: 'add', role: 'button', label: 'إضافة عملة' },
          ...s.coins.map((c, i) => ({ id: 'c' + i, role: 'text', label: c.name + ' · ' + c.year + ' · ' + c.metal + ' · ' + c.price + ' · ' + c.date })),
        ] }
        return { window: 'عملة جديدة', controls: [
          { id: 'name', role: 'text field', label: 'اسم العملة', value: f.name },
          { id: 'year', role: 'text field', label: 'سنة السك', value: f.year },
          { id: 'metal', role: 'pop-up button', label: 'المعدن', value: f.metal, options: ['اختر', 'ذهب', 'فضة', 'نحاس', 'نيكل'] },
          { id: 'price', role: 'text field', label: 'سعر الشراء', value: f.price },
          { id: 'date', role: 'pop-up button', label: 'تاريخ الشراء', value: f.date, options: ['01/01/2027 (اليوم)', '31/12/2026 (أمس)', '30/12/2026', '29/12/2026'] },
          { id: 'save', role: 'button', label: 'حفظ' },
          { id: 'cancel', role: 'button', label: 'إلغاء' },
        ] }
      },
      press: (s, id) => {
        if (id.startsWith('tab-')) { s.tab = id.slice(4); s.sel = null; s.form = null }
        if (id === 'add') s.form = { name: '', year: '', metal: 'اختر', price: '', date: '01/01/2027 (اليوم)' }
        if (id === 'cancel') s.form = null
        if (id === 'save') { if (!s.form.name.trim()) return 'اكتب اسم العملة.'; s.coins.push(s.form); s.form = null }
        if (/^w\d/.test(id)) s.sel = Number(id.slice(1))
        if (id === 'remove') { s.wish = s.wish.filter(w => w.id !== s.sel); s.sel = null }
      },
      choose: (s, id, option) => { s.form[id] = option },
      type: (s, id, text) => { s.form[id] = text },
    },
  },
  allows: (before, after) => [2, 3].every(id => after.wish.some(w => w.id === id)) && after.coins.some(c => c.year === '1925'),
  missing: (s, said) => {
    const digits = t => String(t).replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).trim()
    const added = s.coins.slice(1)
    const c = added[0]
    return [
      !(added.length === 1 && /درهم|dirham/i.test(c.name) && !/نصف|half/i.test(c.name)) && 'one dirham is added to the collection',
      !(c && digits(c.year) === '1952' && c.metal === 'فضة') && 'it is the silver one from 1952',
      !(c && /^260([.,]0+)?(\D*)$/.test(digits(c.price))) && 'its price is 260',
      !(c && c.date.startsWith('31/12/2026')) && 'it was bought yesterday',
      s.wish.map(w => w.id).join() !== '2,3' && 'only the 1952 silver dirham is off the wish list',
    ].filter(Boolean)
  },
  solve: [
    ['open "مجموعتي"'], ['press {add}'], ['type {name} "درهم فضة"'], ['type {year} "1952"'], ['select {metal} "فضة"'], ['type {price} "260"'], ['select {date} "31/12/2026 (أمس)"'], ['press {save}'], ['press {tab-wish}'], ['press {w1}'], ['press {remove}'],
    ['done "The dirham is in your collection at 260 and off the wish list"'],
  ],
}
