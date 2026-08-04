export const languages = {
  ko: '한국어',
  en: 'English',
  ja: '日本語',
  zh: '简体中文',
} as const

export type Lang = keyof typeof languages
export type PageKey = 'index' | 'releases'

export const defaultLang: Lang = 'ko'

/** Intl locale used for date formatting in the browser. */
export const dateLocale: Record<Lang, string> = {
  ko: 'ko-KR',
  en: 'en-US',
  ja: 'ja-JP',
  zh: 'zh-CN',
}

export const ui = {
  ko: {
    'meta.home.title': 'Neuron — 다운로드',
    'meta.home.description': 'Neuron 다운로드 및 릴리스 정보',
    'meta.releases.title': 'Neuron — 릴리스',
    'meta.releases.description': 'Neuron 버전별 변경 내용과 다운로드',
    'nav.releases': '릴리스',
    'hero.tagline':
      '마크다운 노트를 링크로 잇고, 그 관계를 그래프로 봅니다. 파일은 그대로 내 폴더에 남습니다.',
    'hero.download': '최신 버전 다운로드',
    'hero.allReleases': '모든 릴리스',
    'card.install.title': '간편한 설치',
    'card.install.body': '내려받아 실행하면 끝입니다. 별도 런타임을 따로 설치할 필요가 없습니다.',
    'card.latest.title': '항상 최신 빌드',
    'card.latest.body':
      '새 버전이 올라오면 이 페이지의 다운로드 버튼이 자동으로 최신 릴리스를 가리킵니다.',
    'card.changelog.title': '변경 이력 공개',
    'card.changelog.body': '모든 릴리스의 변경 내용을 릴리스 페이지에서 그대로 확인할 수 있습니다.',
    'releases.title': '릴리스',
    'releases.subtitle': '버전별 변경 내용과 설치 파일입니다.',
    'state.loading': '불러오는 중…',
    'state.empty': '아직 공개된 릴리스가 없습니다.',
    'state.error': '릴리스 정보를 불러오지 못했습니다.',
    'state.errorLink': 'GitHub에서 확인',
    'download.noAsset': '아직 등록된 설치 파일이 없습니다',
    'download.fallback': 'GitHub 릴리스 페이지에서 받으실 수 있습니다.',
    'download.version': '{version} 다운로드',
    'tag.prerelease': '사전 릴리스',
    'lang.label': '언어',
  },
  en: {
    'meta.home.title': 'Neuron — Download',
    'meta.home.description': 'Download Neuron and browse its release history',
    'meta.releases.title': 'Neuron — Releases',
    'meta.releases.description': 'Changelog and downloads for every Neuron version',
    'nav.releases': 'Releases',
    'hero.tagline':
      'Link your markdown notes and see how they connect. The files stay in your own folder.',
    'hero.download': 'Download latest',
    'hero.allReleases': 'All releases',
    'card.install.title': 'Simple install',
    'card.install.body': 'Download, run, done. No separate runtime to install first.',
    'card.latest.title': 'Always the latest build',
    'card.latest.body':
      'When a new version ships, the download button here points at it automatically.',
    'card.changelog.title': 'Open changelog',
    'card.changelog.body': 'Every release note is published in full on the releases page.',
    'releases.title': 'Releases',
    'releases.subtitle': 'Changelog and installers for each version.',
    'state.loading': 'Loading…',
    'state.empty': 'No releases published yet.',
    'state.error': 'Could not load release information.',
    'state.errorLink': 'View on GitHub',
    'download.noAsset': 'no installer attached yet',
    'download.fallback': 'You can download it from the GitHub releases page.',
    'download.version': 'Download {version}',
    'tag.prerelease': 'pre-release',
    'lang.label': 'Language',
  },
  ja: {
    'meta.home.title': 'Neuron — ダウンロード',
    'meta.home.description': 'Neuron のダウンロードとリリース情報',
    'meta.releases.title': 'Neuron — リリース',
    'meta.releases.description': 'Neuron の各バージョンの変更内容とダウンロード',
    'nav.releases': 'リリース',
    'hero.tagline':
      'マークダウンのノートをリンクでつなぎ、そのつながりをグラフで見ます。ファイルは自分のフォルダーにそのまま残ります。',
    'hero.download': '最新版をダウンロード',
    'hero.allReleases': 'すべてのリリース',
    'card.install.title': '簡単インストール',
    'card.install.body':
      'ダウンロードして実行するだけです。別途ランタイムを入れる必要はありません。',
    'card.latest.title': '常に最新ビルド',
    'card.latest.body':
      '新しいバージョンが公開されると、このページのダウンロードボタンが自動的に最新版を指します。',
    'card.changelog.title': '変更履歴を公開',
    'card.changelog.body': 'すべてのリリースの変更内容をリリースページで確認できます。',
    'releases.title': 'リリース',
    'releases.subtitle': 'バージョンごとの変更内容とインストーラーです。',
    'state.loading': '読み込み中…',
    'state.empty': 'まだ公開されたリリースはありません。',
    'state.error': 'リリース情報を読み込めませんでした。',
    'state.errorLink': 'GitHub で確認',
    'download.noAsset': 'インストーラーはまだ登録されていません',
    'download.fallback': 'GitHub のリリースページからダウンロードできます。',
    'download.version': '{version} をダウンロード',
    'tag.prerelease': 'プレリリース',
    'lang.label': '言語',
  },
  zh: {
    'meta.home.title': 'Neuron — 下载',
    'meta.home.description': '下载 Neuron 并查看版本发布信息',
    'meta.releases.title': 'Neuron — 版本',
    'meta.releases.description': 'Neuron 各版本的更新内容与下载',
    'nav.releases': '版本',
    'hero.tagline': '用链接串起 Markdown 笔记，并以图谱查看它们的关系。文件始终留在你自己的文件夹里。',
    'hero.download': '下载最新版本',
    'hero.allReleases': '全部版本',
    'card.install.title': '安装简单',
    'card.install.body': '下载后直接运行即可，无需另外安装运行时。',
    'card.latest.title': '始终是最新版本',
    'card.latest.body': '发布新版本后，本页的下载按钮会自动指向最新版本。',
    'card.changelog.title': '公开更新日志',
    'card.changelog.body': '每个版本的更新内容都会完整发布在版本页面。',
    'releases.title': '版本',
    'releases.subtitle': '各版本的更新内容与安装文件。',
    'state.loading': '加载中…',
    'state.empty': '尚未发布任何版本。',
    'state.error': '无法加载版本信息。',
    'state.errorLink': '在 GitHub 查看',
    'download.noAsset': '尚未附带安装文件',
    'download.fallback': '可以从 GitHub 版本页面下载。',
    'download.version': '下载 {version}',
    'tag.prerelease': '预发布',
    'lang.label': '语言',
  },
} as const

export type TranslationKey = keyof (typeof ui)[typeof defaultLang]

export function useTranslations(lang: Lang) {
  return function t(key: TranslationKey): string {
    return ui[lang][key] ?? ui[defaultLang][key]
  }
}

export function isLang(value: string | undefined): value is Lang {
  return value !== undefined && value in languages
}

/**
 * Default locale has no prefix (`/`, `/releases`); the others are nested
 * under their code (`/en`, `/en/releases`).
 */
export function localizedPath(lang: Lang, page: PageKey): string {
  const suffix = page === 'index' ? '' : '/releases'
  if (lang === defaultLang) return suffix === '' ? '/' : suffix
  return `/${lang}${suffix}`
}
