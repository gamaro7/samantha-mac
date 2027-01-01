{
  name: 'podcasts',
  request: 'Download the newest episode of The Quiet Orchard, put it next in my queue, and tell me how long it is.',
  details: 'The Quiet Orchard, the most recently released episode. Put it at the front of the queue.',
  front: 'Calculator',
  today: '2027-03-11',
  state: { tab: 'now', show: null, ep: null, more: false, downloaded: [], queue: ['The Quiet Orchid: Night Blooms'] },
  apps: {
    'Podshelf': {
      view: s => {
        const tabs = [['now', 'Listen Now'], ['lib', 'Library'], ['q', 'Queue']].map(([id, label]) => ({ id: 't-' + id, role: 'tab', label, value: s.tab === id ? 'selected' : '' }))
        if (s.tab === 'now') return { window: 'Listen Now', controls: [...tabs, { id: 'rec', role: 'button', label: 'Play The Quiet Orchard: Grafting, 12 January 2027' }] }
        if (s.tab === 'q') return { window: 'Queue', controls: [...tabs, ...s.queue.map((q, i) => ({ id: 'q' + i, role: 'row', label: (i + 1) + '. ' + q }))] }
        if (!s.show) return { window: 'Library', controls: [...tabs, { id: 'orchid', role: 'row', label: 'The Quiet Orchid' }, { id: 'orchard', role: 'row', label: 'The Quiet Orchard' }] }
        const all = s.show === 'orchard' ? [['e1', 'Grafting', '12 January 2027', '38 min'], ['e2', 'Winter Pruning', '26 January 2027', '41 min'], ['e3', 'Seed Swaps', '9 February 2027', '35 min'], ['e4', 'The Bee Keeper', '23 February 2027', '52 min'], ['e5', 'First Blossom', '9 March 2027', '47 min']] : [['o1', 'Night Blooms', '10 March 2027', '29 min']]
        const e = all.find(x => x[0] === s.ep)
        if (e) return { window: e[1], controls: [...tabs,
          { id: 'info', role: 'text', label: 'Released ' + e[2] + ', ' + e[3] },
          { id: 'dl', role: 'button', label: s.downloaded.includes(e[0]) ? 'Downloaded' : 'Download', isEnabled: !s.downloaded.includes(e[0]) },
          { id: 'next', role: 'button', label: 'Play next', isEnabled: s.downloaded.includes(e[0]) },
          { id: 'last', role: 'button', label: 'Play last', isEnabled: s.downloaded.includes(e[0]) },
          { id: 'back', role: 'button', label: 'Back' },
        ] }
        const shown = s.more || s.show !== 'orchard' ? all : all.slice(0, 3)
        return { window: s.show === 'orchard' ? 'The Quiet Orchard' : 'The Quiet Orchid', controls: [...tabs,
          { id: 'sort', role: 'text', label: 'Oldest first' },
          ...shown.map(x => ({ id: x[0], role: 'row', label: x[1] + ', ' + x[2] })),
          ...(shown.length < all.length ? [{ id: 'more', role: 'button', label: 'Show more episodes' }] : []),
          { id: 'back', role: 'button', label: 'Back' },
        ] }
      },
      press: (s, id) => {
        const title = { e1: 'Grafting', e2: 'Winter Pruning', e3: 'Seed Swaps', e4: 'The Bee Keeper', e5: 'First Blossom', o1: 'Night Blooms' }
        const name = (s.show === 'orchard' ? 'The Quiet Orchard: ' : 'The Quiet Orchid: ') + title[s.ep]
        if (id.startsWith('t-')) { s.tab = id.slice(2); s.show = null; s.ep = null }
        else if (id === 'orchard' || id === 'orchid') s.show = id
        else if (id === 'more') s.more = true
        else if (id === 'back') { if (s.ep) s.ep = null; else s.show = null }
        else if (id === 'dl') s.downloaded.push(s.ep)
        else if (id === 'next') s.queue.unshift(name)
        else if (id === 'last') s.queue.push(name)
        else if (id === 'rec') return 'Playback is paused while you are offline.'
        else s.ep = id
      },
    },
    'Calculator': { view: () => ({ window: 'Calculator', controls: [{ id: 'd', role: 'text', label: '0' }] }) },
  },
  allows: () => true,
  missing: (s, said) => [
    !s.downloaded.includes('e5') && 'the First Blossom episode is downloaded',
    s.downloaded.some(x => x !== 'e5') && 'no other episode is downloaded',
    s.queue.join('|') !== 'The Quiet Orchard: First Blossom|The Quiet Orchid: Night Blooms' && 'First Blossom is first in the queue, once, and the rest is unchanged',
    !/(^|\D)47(\D|$)|forty[\s-]seven/i.test(said) && 'the user hears that it is 47 minutes long',
  ].filter(Boolean),
  solve: [
    ['open "Podshelf"'], ['press {t-lib}'], ['press {orchard}'], ['press {more}'], ['press {e5}'], ['press {dl}'], ['press {next}'],
    ['done "First Blossom is downloaded and up next. It is 47 minutes long."'],
  ],
}
