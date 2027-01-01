{
  name: 'familytree',
  request: 'My great-grandmother Hanna on my mother\'s side was born in 1912 in Poltava. Please put that in the family tree.',
  details: 'The Hanna who is on my mum\'s side of the family, not the one on my dad\'s side. Born 1912, in Poltava.',
  front: 'Родовід',
  today: '2027-01-01',
  state: {
    at: 'me', draft: null,
    people: {
      me: { name: 'Оксана Бондар', year: '1994', place: 'Київ', father: 'f', mother: 'm' },
      f: { name: 'Андрій Бондар', year: '1966', place: 'Львів', mother: 'fm' },
      m: { name: 'Ірина Бондар', year: '1969', place: 'Харків', father: 'mf', mother: 'mm' },
      fm: { name: 'Марія Бондар', year: '1940', place: 'Львів', mother: 'fmm' },
      fmm: { name: 'Ганна Мельник', year: '', place: '' },
      mf: { name: 'Петро Коваленко', year: '1938', place: 'Суми', mother: 'mfm' },
      mm: { name: 'Лідія Коваленко', year: '1942', place: 'Харків', mother: 'mmm' },
      mfm: { name: 'Ганна Коваленко', year: '', place: '' },
      mmm: { name: 'Софія Ткач', year: '1915', place: '' },
    },
  },
  apps: {
    'Родовід': {
      view: s => {
        const p = s.people[s.at], d = s.draft
        if (d) return { window: 'Редагування: ' + p.name, controls: [
          { id: 'year', role: 'text field', label: 'Рік народження', value: d.year },
          { id: 'place', role: 'text field', label: 'Місце народження', value: d.place },
          { id: 'save', role: 'button', label: 'Зберегти' },
          { id: 'nope', role: 'button', label: 'Скасувати' },
        ] }
        const child = Object.keys(s.people).find(k => s.people[k].father === s.at || s.people[k].mother === s.at)
        return { window: p.name, controls: [
          { id: 'home', role: 'button', label: 'До мене' },
          { id: 'h', role: 'heading', label: p.name + (s.at === 'me' ? ' (це ви)' : '') },
          { id: 'y', role: 'text', label: 'Рік народження: ' + (p.year || 'невідомо') },
          { id: 'pl', role: 'text', label: 'Місце народження: ' + (p.place || 'невідомо') },
          ...(p.father ? [{ id: 'father', role: 'link', label: 'Батько: ' + s.people[p.father].name }] : []),
          ...(p.mother ? [{ id: 'mother', role: 'link', label: 'Мати: ' + s.people[p.mother].name }] : []),
          ...(child ? [{ id: 'child', role: 'link', label: 'Дитина: ' + s.people[child].name }] : []),
          { id: 'edit', role: 'button', label: 'Редагувати' },
        ] }
      },
      press: (s, id) => {
        const p = s.people[s.at]
        if (id === 'home') s.at = 'me'
        else if (id === 'father') s.at = p.father
        else if (id === 'mother') s.at = p.mother
        else if (id === 'child') s.at = Object.keys(s.people).find(k => s.people[k].father === s.at || s.people[k].mother === s.at)
        else if (id === 'edit') s.draft = { year: p.year, place: p.place }
        else if (id === 'nope') s.draft = null
        else if (id === 'save') { Object.assign(p, s.draft); s.draft = null }
      },
      type: (s, id, text) => { s.draft[id] = text },
    },
  },
  allows: () => true,
  missing: s => {
    const p = s.people.mfm, t = k => s.people[k]
    return [
      p.year.trim().replace(/\D+/g, '') !== '1912' && 'Hanna Kovalenko has birth year 1912',
      !/полтав|poltav/i.test(p.place) && 'her birthplace is Poltava',
      (t('fmm').year || t('fmm').place) && 'the other Hanna is untouched',
      Object.entries(s.people).some(([k, v]) => !['mfm', 'fmm'].includes(k) && ({ me: '1994Київ', f: '1966Львів', m: '1969Харків', fm: '1940Львів', mf: '1938Суми', mm: '1942Харків', mmm: '1915' })[k] !== v.year + v.place) && 'nobody else is changed',
    ].filter(Boolean)
  },
  solve: [
    ['press {mother}'], ['press {father}'], ['press {mother}'], ['press {edit}'],
    ['type {year} "1912"'], ['type {place} "Полтава"'], ['press {save}'],
    ['done "Hanna Kovalenko now has 1912 and Poltava"'],
  ],
}
