/// What the app opens with. It only opens there: nothing listens and nothing is
/// shared before someone says so. A session that was running comes first.
enum StartPage { cameras, phones, microphone, landing }

String startPageToName(StartPage page) => page.name;

/// Home cameras for anything unknown.
StartPage startPageFromName(Object? raw) => StartPage.values
    .firstWhere((p) => p.name == raw, orElse: () => StartPage.cameras);
