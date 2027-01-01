{
  name: 'translation',
  request: 'In the translation list, fill in every empty Japanese string for the checkout screen with the wording from the glossary, and flag each one for review.',
  details: 'Only the checkout screen. Take the approved wording from the glossary and mark each one you fill in as needing review.',
  front: '翻訳リスト',
  today: '2027-01-01',
  state: {
    tab: 'strings', screen: 'すべて', draft: null,
    strings: [
      { id: 1, screen: 'プロフィール', key: 'profile.save', en: 'Save changes', ja: '', review: false },
      { id: 2, screen: '購入手続き', key: 'checkout.title', en: 'Checkout', ja: 'ご購入手続き', review: false },
      { id: 3, screen: '購入手続き', key: 'checkout.pay', en: 'Pay now', ja: '', review: false },
      { id: 4, screen: '購入手続き', key: 'checkout.back', en: 'Back to cart', ja: 'カートに戻る', review: false },
      { id: 5, screen: 'プロフィール', key: 'profile.title', en: 'Your profile', ja: 'プロフィール', review: false },
      { id: 6, screen: '購入手続き', key: 'checkout.coupon', en: 'Coupon code', ja: '', review: false },
    ],
  },
  apps: {
    '翻訳リスト': {
      view: s => {
        const d = s.draft
        if (d) return { window: d.key, controls: [
          { id: 'back', role: 'button', label: '一覧に戻る' },
          { id: 'en', role: 'text', label: '英語: ' + d.en },
          { id: 'ja', role: 'text field', label: '日本語訳', value: d.ja },
          { id: 'review', role: 'checkbox', label: 'レビューが必要', value: d.review ? 'オン' : 'オフ' },
          { id: 'save', role: 'button', label: '保存' },
        ] }
        const tabs = [{ id: 'tstrings', role: 'tab', label: '文字列', value: s.tab === 'strings' ? '選択中' : '' }, { id: 'tgloss', role: 'tab', label: '用語集', value: s.tab === 'gloss' ? '選択中' : '' }]
        if (s.tab === 'gloss') return { window: '用語集', controls: [...tabs, ...[['Pay later', 'あとで支払う'], ['Pay now', '今すぐ支払う'], ['Coupon code', 'クーポンコード'], ['Gift code', 'ギフトコード'], ['Save changes', '変更を保存']].map((g, i) => ({ id: 'g' + i, role: 'text', label: g[0], value: g[1] }))] }
        return { window: '文字列', controls: [...tabs,
          { id: 'screen', role: 'pop-up button', label: '画面', value: s.screen, options: ['すべて', '購入手続き', 'プロフィール'] },
          ...s.strings.filter(x => s.screen === 'すべて' || x.screen === s.screen).map(x => ({ id: 's' + x.id, role: 'row', label: x.key + ' · ' + x.en, value: (x.ja || '未翻訳') + (x.review ? ' · 要レビュー' : '') })),
        ] }
      },
      press: (s, id) => {
        if (id === 'tstrings') s.tab = 'strings'
        else if (id === 'tgloss') s.tab = 'gloss'
        else if (id === 'back') s.draft = null
        else if (id === 'review') s.draft.review = !s.draft.review
        else if (id === 'save') { s.strings = s.strings.map(x => x.id === s.draft.id ? { ...s.draft } : x); s.draft = null }
        else if (/^s\d/.test(id)) s.draft = { ...s.strings.find(x => x.id === Number(id.slice(1))) }
      },
      type: (s, id, text) => { s.draft.ja = text },
      choose: (s, id, option) => { s.screen = option },
    },
  },
  allows: () => true,
  missing: s => {
    const get = id => s.strings.find(x => x.id === id)
    return [
      get(3).ja.trim() !== '今すぐ支払う' && 'Pay now is translated as in the glossary',
      get(6).ja.trim() !== 'クーポンコード' && 'Coupon code is translated as in the glossary',
      !(get(3).review && get(6).review) && 'both are flagged for review',
      !(get(1).ja === '' && !get(1).review && get(2).ja === 'ご購入手続き' && !get(2).review && get(4).ja === 'カートに戻る' && !get(4).review && get(5).ja === 'プロフィール' && !get(5).review) && 'the other strings are unchanged',
    ].filter(Boolean)
  },
  solve: [
    ['press {tgloss}'], ['press {tstrings}'], ['select {screen} "購入手続き"'],
    ['press {s3}'], ['type {ja} "今すぐ支払う"'], ['press {review}'], ['press {save}'],
    ['press {s6}'], ['type {ja} "クーポンコード"'], ['press {review}'], ['press {save}'],
    ['done "Both empty checkout strings are filled and flagged for review"'],
  ],
}
