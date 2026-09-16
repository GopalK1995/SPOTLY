import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/spotly_user.dart';
import '../../../shared/repositories/people_directory.dart';
import '../../auth/auth_providers.dart';
import '../friend_providers.dart';
import 'friend_row.dart';

/// Find someone by name and add them.
///
/// Replaces Phase 6's "people you can add", which listed every user row on the
/// device. That was four invented people then and would be the entire user
/// base now — "add a friend" turning into "browse everyone who uses this app".
class PeopleSearch extends ConsumerStatefulWidget {
  final void Function(String userId) onAdd;

  const PeopleSearch({super.key, required this.onAdd});

  @override
  ConsumerState<PeopleSearch> createState() => _PeopleSearchState();
}

class _PeopleSearchState extends ConsumerState<PeopleSearch> {
  final _controller = TextEditingController();
  Timer? _debounce;

  List<SpotlyUser> _results = const [];
  bool _searching = false;

  /// Whether a search has completed for the current text, so the screen can
  /// tell "nothing typed yet" from "nobody by that name".
  bool _searched = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    // A request per keystroke would be a request per keystroke. 300ms is
    // longer than the gap between letters and shorter than a pause for
    // thought.
    _debounce?.cancel();

    if (value.trim().length < PeopleDirectory.minQueryLength) {
      setState(() {
        _results = const [];
        _searched = false;
        _searching = false;
      });
      return;
    }

    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 300), () => _run(value));
  }

  Future<void> _run(String query) async {
    final me = ref.read(authRepositoryProvider).currentUser;
    if (me == null) return;

    final found = await ref
        .read(peopleDirectoryProvider)
        .search(query: query, excludingUserId: me.id);

    // The field may have moved on while this was in flight. Showing results
    // for a query the user has already replaced is worse than showing none.
    if (!mounted || _controller.text != query) return;
    setState(() {
      _results = found;
      _searching = false;
      _searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: TextField(
            controller: _controller,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: AppColors.text),
            decoration: InputDecoration(
              hintText: 'Search by name',
              hintStyle: const TextStyle(color: AppColors.muted),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: AppColors.muted,
              ),
              filled: true,
              fillColor: AppColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.primary),
              ),
            ),
          ),
        ),
        if (_searching)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (_results.isNotEmpty)
          Container(
            color: AppColors.surface,
            child: Column(
              children: [
                for (final u in _results)
                  FriendRow(user: u, onAdd: () => widget.onAdd(u.id)),
              ],
            ),
          )
        else if (_searched)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(
              // Says nothing about whether the person exists. A search that
              // reports "no such user" is an account-enumeration tool.
              'Nobody found by that name.',
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(
              'Type at least ${PeopleDirectory.minQueryLength} letters of '
              'their name.',
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
          ),
      ],
    );
  }
}
