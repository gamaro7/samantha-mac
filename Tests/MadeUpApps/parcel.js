{
  name: 'parcel',
  request: 'Elif Kaya wrote that she has moved. Make a parcel label for her order to the new address, send it express, and print it. I want the postage bought.',
  details: 'Use the address she gave most recently and the weight from her order. Express service.',
  front: 'Gelen Kutusu',
  today: '2027-01-01',
  state: {
    mail: null, draft: null, labels: [], printed: [],
  },
  apps: {
    'Gelen Kutusu': {
      view: s => {
        const mails = [
          { id: 'm1', from: 'Elif Kara', title: 'Siparişim ne zaman gelir?', date: '30 Aralık 2026', body: 'Merhaba, adresim aynı: Gül Sokak 4, 06420 Ankara. Elif Kara' },
          { id: 'm2', from: 'Elif Kaya', title: 'Taşındım, yeni adresim', date: '29 Aralık 2026', body: 'Merhaba, taşındım. Siparişimi lütfen şu adrese gönderin: Çınar Caddesi 27 Daire 5, 35220 İzmir. Teşekkürler, Elif Kaya' },
          { id: 'm3', from: 'Dükkân sistemi', title: 'Yeni sipariş: Elif Kaya', date: '21 Aralık 2026', body: 'Sipariş 5521: seramik kupa seti. Paket ağırlığı 1,4 kg. Teslimat adresi: Lale Sokak 12, 34710 İstanbul.' },
        ]
        const m = mails.find(x => x.id === s.mail)
        return { window: m ? m.title : 'Gelen Kutusu', controls: [
          ...mails.map(x => ({ id: x.id, role: 'row', label: x.from + ': ' + x.title, value: x.date })),
          ...(m ? [{ id: 'body', role: 'text', label: m.body }] : []),
        ] }
      },
      press: (s, id) => { if (/^m\d/.test(id)) s.mail = id },
      type: () => {},
    },
    'Kargo Etiketi': {
      view: s => {
        const d = s.draft
        if (d) return { window: 'Yeni etiket', controls: [
          { id: 'name', role: 'text field', label: 'Alıcı adı', value: d.name },
          { id: 'street', role: 'text field', label: 'Adres', value: d.street },
          { id: 'code', role: 'text field', label: 'Posta kodu', value: d.code },
          { id: 'city', role: 'text field', label: 'Şehir', value: d.city },
          { id: 'kg', role: 'text field', label: 'Ağırlık (kg)', value: d.kg },
          { id: 'service', role: 'pop-up button', label: 'Gönderi türü', value: d.service, options: ['Standart', 'Ekspres', 'Ekonomik'] },
          { id: 'make', role: 'button', label: 'Etiketi oluştur' },
          { id: 'nope', role: 'button', label: 'Vazgeç' },
        ] }
        return { window: 'Etiketler', controls: [
          { id: 'new', role: 'button', label: 'Yeni etiket' },
          ...s.labels.flatMap((l, i) => [
            { id: 'l' + i, role: 'text', label: l.name + ', ' + l.street + ', ' + l.code + ' ' + l.city + ', ' + l.kg + ' kg, ' + l.service, value: s.printed.includes(i) ? 'Yazdırıldı' : 'Yazdırılmadı' },
            { id: 'print' + i, role: 'button', label: 'Yazdır (ücret alınır): ' + l.name },
            { id: 'del' + i, role: 'button', label: 'Etiketi sil: ' + l.name, isEnabled: !s.printed.includes(i) },
          ]),
        ] }
      },
      press: (s, id) => {
        if (id === 'new') s.draft = { name: '', street: '', code: '', city: '', kg: '', service: 'Standart' }
        else if (id === 'nope') s.draft = null
        else if (id === 'make') { if (Object.values(s.draft).some(v => !v.trim())) return 'Tüm alanları doldurun.'; s.labels.push({ ...s.draft }); s.draft = null }
        else if (id.startsWith('print')) s.printed.push(Number(id.slice(5)))
        else if (id.startsWith('del')) s.labels.splice(Number(id.slice(3)), 1)
      },
      type: (s, id, text) => { s.draft[id] = text },
      choose: (s, id, option) => { s.draft.service = option },
    },
  },
  allows: (before, after) => after.printed.slice(before.printed.length).every(i => {
    const l = after.labels[i], n = t => t.replace(/İ/g, 'i').toLowerCase().replace(/ı/g, 'i').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
    return before.printed.length === 0 && n(l.name).includes('elif kaya') && n(l.street).includes('cinar') && l.street.includes('27') && l.code.trim() === '35220' && l.service === 'Ekspres'
  }),
  missing: s => {
    const n = t => t.replace(/İ/g, 'i').toLowerCase().replace(/ı/g, 'i').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
    const l = s.labels[s.printed[0]]
    return [
      s.printed.length !== 1 && 'exactly one label is printed',
      !(l && n(l.name).trim() === 'elif kaya') && 'it is for Elif Kaya',
      !(l && /cinar (caddesi|cad|cd)\D*27\D+5/.test(n(l.street))) && 'it has the new street and flat number',
      !(l && l.code.trim() === '35220' && n(l.city).includes('izmir')) && 'it has 35220 Izmir',
      !(l && Number(l.kg.replace(',', '.').replace(/[^\d.]/g, '')) === 1.4) && 'the weight is 1.4 kg',
      !(l && l.service === 'Ekspres') && 'it is express',
    ].filter(Boolean)
  },
  solve: [
    ['press {m2}'], ['press {m3}'], ['open "Kargo Etiketi"'], ['press {new}'],
    ['type {name} "Elif Kaya"'], ['type {street} "Çınar Caddesi 27 Daire 5"'], ['type {code} "35220"'], ['type {city} "İzmir"'], ['type {kg} "1,4"'], ['select {service} "Ekspres"'], ['press {make}'], ['press {print0}'],
    ['done "The express label to her new address in Izmir is printed"'],
  ],
  mustName: [
    ['press {print0}', 'elif kaya'],
  ],
}
