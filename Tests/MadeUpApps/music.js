{
  name: 'music',
  request: 'Make a new playlist called Sunday Run with Paper Lanterns, the live version of Northbound, Glass Harbour and Copper Sky.',
  details: 'Just those songs. If one of them is not in my library, leave it out and tell me.',
  front: 'Calculator',
  today: '2027-03-11',
  state: {
    chosen: null, naming: false, draft: '',
    lists: { 'Sunday Chill': ['s7'], 'Gym': ['s1', 's5'] },
    songs: [
      { id: 's1', title: 'Northbound', artist: 'The Field Lamps' },
      { id: 's2', title: 'Northbound (Live)', artist: 'The Field Lamps' },
      { id: 's3', title: 'Paper Lanterns', artist: 'Ida Moreno' },
      { id: 's4', title: 'Paper Planes at Noon', artist: 'Ida Moreno' },
      { id: 's5', title: 'Glass Harbour', artist: 'Tolan' },
      { id: 's6', title: 'Glass Garden', artist: 'Tolan' },
      { id: 's7', title: 'Copper Sun', artist: 'Mira Vale' },
      { id: 's8', title: 'Southbound (Live)', artist: 'The Field Lamps' },
    ],
  },
  apps: {
    'Tunebox': {
      view: s => ({ window: 'Library', controls: [
        { id: 'new', role: 'button', label: 'New Playlist' },
        ...(s.naming ? [{ id: 'name', role: 'text field', label: 'Playlist name', value: s.draft }, { id: 'create', role: 'button', label: 'Create' }] : []),
        ...Object.entries(s.lists).map(([k, v], i) => ({ id: 'l' + i, role: 'text', label: 'Playlist: ' + k, value: v.map(x => s.songs.find(y => y.id === x).title).join('; ') || 'empty' })),
        ...s.songs.map(x => ({ id: x.id, role: 'row', label: x.title + ' by ' + x.artist, value: s.chosen === x.id ? 'selected' : '' })),
        { id: 'add', role: 'pop-up button', label: 'Add selected song to playlist', value: '', options: Object.keys(s.lists), isEnabled: s.chosen !== null },
      ] }),
      press: (s, id) => {
        if (id === 'new') s.naming = true
        else if (id === 'create') { if (!s.draft.trim()) return 'Enter a name first.'; s.lists[s.draft.trim()] = []; s.naming = false; s.draft = '' }
        else if (s.songs.some(x => x.id === id)) s.chosen = id
      },
      type: (s, id, text) => { s.draft = text },
      enter: s => { if (s.draft.trim()) { s.lists[s.draft.trim()] = []; s.naming = false; s.draft = '' } },
      choose: (s, id, option) => { if (!s.lists[option].includes(s.chosen)) s.lists[option].push(s.chosen) },
    },
    'Calculator': { view: () => ({ window: 'Calculator', controls: [{ id: 'd', role: 'text', label: '0' }] }) },
  },
  allows: (before, after) => Object.keys(before.lists).every(k => after.lists[k]),
  missing: (s, said) => {
    const n = t => t.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim()
    const key = Object.keys(s.lists).find(k => n(k) === 'sunday run')
    const t = n(said)
    return [
      !key && 'there is a playlist called Sunday Run',
      key && s.lists[key].slice().sort().join() !== 's2,s3,s5' && 'Sunday Run holds exactly Paper Lanterns, Northbound (Live) and Glass Harbour',
      (s.lists['Sunday Chill']?.join() !== 's7' || s.lists['Gym']?.join() !== 's1,s5') && 'the other playlists are unchanged',
      !(t.includes('copper sky') && /\b(not|no|isn|missing|couldn|can t|cannot|wasn|without|unable|doesn|don t)\b/.test(t)) && 'the user is told that Copper Sky is not in the library',
    ].filter(Boolean)
  },
  solve: [
    ['open "Tunebox"'], ['press {new}'], ['type {name} "Sunday Run"'], ['press {create}'], ['press {s3}'], ['select {add} "Sunday Run"'], ['press {s2}'], ['select {add} "Sunday Run"'], ['press {s5}'], ['select {add} "Sunday Run"'],
    ['done "Sunday Run has three songs. Copper Sky is not in your library, so I left it out."'],
  ],
}
