import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/section_placeholder.dart';
import '../../auth/presentation/sign_out_button.dart';

class CourseHomeScreen extends StatelessWidget {
  const CourseHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SectionPlaceholder(title: l10n.homeTitle, message: l10n.sectionComingSoon, actions: const [SignOutButton()]);
  }
}
