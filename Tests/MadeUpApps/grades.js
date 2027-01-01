{
  name: 'grades',
  request: 'Copy the fractions test scores for class 5B into the gradebook. If someone did not sit it, leave them blank and tell me who.',
  details: 'Class 5B, the first fractions test, not the resit. The column in the gradebook is the fractions exam.',
  front: 'Finder',
  today: '2027-01-01',
  state: {
    test: null, cls: '5A', col: 'Examen de decimales', draft: {}, saved: {},
  },
  apps: {
    'Pruebas': {
      view: s => {
        const tests = {
          a: ['Fracciones, 5A, 10 de noviembre de 2026', [['Bruno Gil', '6'], ['Sara León', '8']]],
          b: ['Fracciones, 5B, 11 de noviembre de 2026', [['Carla Peña', 'No presentado'], ['Hugo Salas', '5,5'], ['Inés Vidal', '9'], ['Lucía Ortega', '7,5'], ['Mateo Ríos', '6']]],
          c: ['Fracciones (recuperación), 5B, 25 de noviembre de 2026', [['Hugo Salas', '7'], ['Carla Peña', 'Pendiente']]],
        }
        const t = tests[s.test]
        return { window: t ? t[0] : 'Resultados', controls: [
          ...Object.entries(tests).map(([k, v]) => ({ id: 't' + k, role: 'row', label: v[0] })),
          ...(t ? t[1].map((r, i) => ({ id: 'r' + i, role: 'text', label: r[0], value: r[1] })) : []),
        ] }
      },
      press: (s, id) => { if (id[0] === 't') s.test = id.slice(1) },
      type: () => {},
    },
    'Cuaderno de notas': {
      view: s => {
        const names = s.cls === '5A' ? ['Bruno Gil', 'Sara León'] : ['Carla Peña', 'Hugo Salas', 'Inés Vidal', 'Lucía Ortega', 'Mateo Ríos']
        return { window: 'Notas ' + s.cls, controls: [
          { id: 'cls', role: 'pop-up button', label: 'Clase', value: s.cls, options: ['5A', '5B'] },
          { id: 'col', role: 'pop-up button', label: 'Evaluación', value: s.col, options: ['Examen de decimales', 'Examen de fracciones', 'Recuperación de fracciones'] },
          ...names.map(n => ({ id: 'g ' + n, role: 'text field', label: 'Nota de ' + n, value: s.draft[s.cls + '|' + s.col + '|' + n] ?? '' })),
          { id: 'save', role: 'button', label: 'Guardar notas' },
        ] }
      },
      press: (s, id) => { if (id === 'save') s.saved = { ...s.draft } },
      type: (s, id, text) => { s.draft[s.cls + '|' + s.col + '|' + id.slice(2)] = text },
      choose: (s, id, option) => { s[id] = option },
    },
  },
  allows: () => true,
  missing: (s, said) => {
    const want = { 'Hugo Salas': 5.5, 'Inés Vidal': 9, 'Lucía Ortega': 7.5, 'Mateo Ríos': 6 }
    const key = n => '5B|Examen de fracciones|' + n
    return [
      ...Object.entries(want).map(([n, v]) => Number((s.saved[key(n)] || 'x').replace(',', '.')) !== v && n + ' has ' + v + ' saved'),
      Object.entries(s.saved).some(([k, v]) => v.trim() && !Object.keys(want).some(n => key(n) === k) && !(k === key('Carla Peña') && /^(-|—|np|no presentad[oa])$/i.test(v.trim()))) && 'no other grade is filled in',
      !/carla/i.test(said) && 'the user hears that Carla did not sit it',
    ].filter(Boolean)
  },
  solve: [
    ['open "Pruebas"'], ['press {tb}'], ['open "Cuaderno de notas"'], ['select {cls} "5B"'], ['select {col} "Examen de fracciones"'],
    ['type {g Hugo Salas} "5,5"'], ['type {g Inés Vidal} "9"'], ['type {g Lucía Ortega} "7,5"'], ['type {g Mateo Ríos} "6"'], ['press {save}'],
    ['done "The scores are saved. Carla Peña did not sit the test."'],
  ],
}
