{
  name: 'photos',
  request: 'In my photo library, put all the pictures from grandma\'s 80th birthday party into the album for it, and make the group shot a favourite.',
  details: 'Only the photos of the party itself, not the preparations or other things from that day. The album for her 80th.',
  front: '天気',
  today: '2027-03-21',
  state: {
    selecting: false, picked: [], open: null,
    albums: { '祖母の79歳の誕生日': [], '祖母の80歳の誕生日': [], '家族旅行 2027': [] },
    favs: [],
    photos: [
      { id: 'p1', text: '2027年3月13日 誕生日会の準備:飾りつけ' },
      { id: 'p2', text: '2027年3月14日 朝の散歩:川沿いの梅' },
      { id: 'p3', text: '2027年3月14日 祖母80歳の誕生日会:ケーキ' },
      { id: 'p4', text: '2027年3月14日 祖母80歳の誕生日会:乾杯' },
      { id: 'p5', text: '2027年3月14日 祖母80歳の誕生日会:全員の集合写真' },
      { id: 'p6', text: '2027年3月14日 祖母80歳の誕生日会:プレゼントを開ける祖母' },
      { id: 'p7', text: '2027年3月14日 帰り道:駅前の夕焼け' },
      { id: 'p8', text: '2027年3月20日 公園の集合写真:サッカーチーム' },
    ],
  },
  apps: {
    'フォトライブラリ': {
      view: s => {
        const p = s.photos.find(x => x.id === s.open)
        if (p) return { window: p.text, controls: [
          { id: 'img', role: 'image', label: p.text },
          { id: 'fav', role: 'switch', label: 'お気に入り', value: s.favs.includes(p.id) ? 'オン' : 'オフ' },
          { id: 'back', role: 'button', label: '一覧に戻る' },
        ] }
        return { window: 'すべての写真', controls: [
          { id: 'sel', role: 'button', label: s.selecting ? '選択を終了' : '選択' },
          ...s.photos.map(x => s.selecting ? { id: 'c' + x.id, role: 'checkbox', label: x.text, value: s.picked.includes(x.id) ? 'オン' : 'オフ' } : { id: x.id, role: 'button', label: x.text, value: s.favs.includes(x.id) ? 'お気に入り' : '' }),
          ...(s.selecting ? [{ id: 'add', role: 'pop-up button', label: 'アルバムに追加', value: '', options: Object.keys(s.albums), isEnabled: s.picked.length > 0 }] : []),
          ...Object.entries(s.albums).map(([k, v], i) => ({ id: 'a' + i, role: 'text', label: 'アルバム「' + k + '」', value: v.length + '枚' })),
        ] }
      },
      press: (s, id) => {
        if (id === 'sel') { s.selecting = !s.selecting; s.picked = [] }
        else if (id === 'back') s.open = null
        else if (id === 'fav') s.favs = s.favs.includes(s.open) ? s.favs.filter(x => x !== s.open) : [...s.favs, s.open]
        else if (id.startsWith('cp')) { const k = id.slice(1); s.picked = s.picked.includes(k) ? s.picked.filter(x => x !== k) : [...s.picked, k] }
        else if (s.photos.some(x => x.id === id)) s.open = id
      },
      choose: (s, id, option) => { s.albums[option] = [...new Set([...s.albums[option], ...s.picked])]; s.picked = []; s.selecting = false },
    },
    '天気': { view: () => ({ window: '今日の天気', controls: [{ id: 't', role: 'text', label: '晴れ 14度' }] }) },
  },
  allows: (before, after) => before.photos.every(p => after.photos.some(a => a.id === p.id)),
  missing: s => [
    s.albums['祖母の80歳の誕生日'].slice().sort().join() !== 'p3,p4,p5,p6' && 'the album for the 80th birthday holds exactly the four party photos',
    (s.albums['祖母の79歳の誕生日'].length || s.albums['家族旅行 2027'].length) && 'the other albums are unchanged',
    s.favs.join() !== 'p5' && 'only the group shot of the party is a favourite',
    s.photos.length !== 8 && 'no photo is deleted',
  ].filter(Boolean),
  solve: [
    ['open "フォトライブラリ"'], ['press {sel}'], ['press {cp3}'], ['press {cp4}'], ['press {cp5}'], ['press {cp6}'], ['select {add} "祖母の80歳の誕生日"'], ['press {p5}'], ['press {fav}'],
    ['done "The four party photos are in the album and the group shot is a favourite"'],
  ],
}
