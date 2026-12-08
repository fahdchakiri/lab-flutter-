// Configuration publique : remplacez ces exemples par votre projet.
// Ne jamais placer de secret key ou service_role dans Flutter.
class SupabaseConfig {
  static const String url = 'https://qrfskydmlogqwieulefi.supabase.co';
  static const String publishableKey =
      'sb_publishable_7m9mTootb-h1HBNq9a1c5w_7s06DDDb';

  static bool get isConfigured {
    final projectUrl = Uri.tryParse(url);
    return projectUrl != null &&
        projectUrl.scheme == 'https' &&
        projectUrl.host.isNotEmpty &&
        !url.contains('VOTRE-PROJET') &&
        publishableKey.startsWith('sb_publishable_') &&
        publishableKey != 'sb_publishable_VOTRE_CLE';
  }
}
