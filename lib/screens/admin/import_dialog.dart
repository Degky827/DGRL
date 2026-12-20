part of 'admin_panel_screen.dart';

extension _ImportDialog on _AdminPanelScreenState {
  Future<void> _showImportDialog() async {
    final importType = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import from Excel'),
        content: const Text('Select the type of data to import:'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'students'),
            child: const Text('Students'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'courses'),
            child: const Text('Courses'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'grades'),
            child: const Text('Grades'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );

    if (importType == null) return;
    await _runImport(importType);
  }

  /// Direct import from Students tab
  Future<void> _importStudents() => _runImport('students');

  /// Direct import from Courses tab
  Future<void> _importCourses() => _runImport('courses');

  /// Direct import from Grades tab
  Future<void> _importGrades() => _runImport('grades');

  Future<void> _runImport(String importType) async {
    if (!mounted) return;

    final service = ExcelImportService();
    final file = await service.pickExcelFile();
    if (file == null || file.bytes == null) return;

    if (!mounted) return;
    _snack('Parsing file...');

    // Parse into staging rows (no DB writes yet)
    ParseResult? parseResult;
    try {
      parseResult = switch (importType) {
        'students' => service.parseStudents(file.bytes!),
        'courses' => service.parseCourses(file.bytes!),
        'grades' => service.parseGrades(file.bytes!),
        _ => null,
      };
    } catch (e) {
      _snack('Parse failed: $e');
      return;
    }

    if (parseResult == null || !mounted) return;

    if (parseResult.rows.isEmpty) {
      _snack(
        parseResult.errors.isEmpty
            ? 'No data rows'
            : parseResult.errors.first.message,
      );
      return;
    }

    // Show staging preview dialog
    final confirmed = await _showStagingPreviewDialog(
      importType: importType,
      parseResult: parseResult,
      service: service,
    );

    if (confirmed == true && mounted) {
      await _loadAll();
    }
  }

  Future<bool?> _showStagingPreviewDialog({
    required String importType,
    required ParseResult parseResult,
    required ExcelImportService service,
  }) {
    final rowsNotifier = ValueNotifier<List<dynamic>>(
      List.from(parseResult.rows),
    );

    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        bool submitting = false;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            final rows = rowsNotifier.value;

            return AlertDialog(
              title: Text(
                'Preview: ${importType[0].toUpperCase()}${importType.substring(1)} Import',
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${rows.length} rows loaded from file'),
                    if (parseResult.errors.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Skipped rows (first three errors):',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      ...parseResult.errors
                          .take(3)
                          .map(
                            (e) => Text(
                              'Row ${e.row}: ${e.message}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.orange,
                              ),
                            ),
                          ),
                    ],
                    const SizedBox(height: 12),
                    const Text(
                      'Editable preview:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: rows.length,
                        itemBuilder: (context, i) {
                          final row = rows[i];
                          return _buildEditableRow(importType, row, i);
                        },
                      ),
                    ),
                    if (submitting)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: LinearProgressIndicator(),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: submitting
                      ? null
                      : () async {
                          setDialogState(() => submitting = true);
                          SubmitResult result;
                          try {
                            result = switch (importType) {
                              'students' => await service.submitStudents(
                                rowsNotifier.value.cast<StagedStudentRow>(),
                              ),
                              'courses' => await service.submitCourses(
                                rowsNotifier.value.cast<StagedCourseRow>(),
                              ),
                              'grades' => await service.submitGrades(
                                rowsNotifier.value.cast<StagedGradeRow>(),
                              ),
                              _ => SubmitResult(
                                successCount: 0,
                                errorCount: 0,
                                errors: ['Invalid type'],
                              ),
                            };
                          } catch (e) {
                            setDialogState(() => submitting = false);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text('Submit failed: $e'),
                                  backgroundColor: AppColors.error,
                                ),
                              );
                            }
                            return;
                          }

                          if (!ctx.mounted) return;
                          Navigator.pop(ctx, true);

                          // Use the screen context after closing the preview.
                          if (!mounted) return;
                          showDialog(
                            context: this.context,
                            builder: (rctx) => AlertDialog(
                              scrollable: true,
                              title: Text(
                                result.hasErrors
                                    ? 'Completed with Errors'
                                    : 'Import Successful',
                              ),
                              content: SizedBox(
                                width: double.maxFinite,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Submitted: ${result.successCount}'),
                                    Text('Errors: ${result.errorCount}'),
                                    if (result.hasErrors) ...[
                                      const SizedBox(height: 12),
                                      const Text(
                                        'Errors:',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      ...result.errors.map(
                                        (e) => Text(
                                          e,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.red,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(rctx),
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          );
                        },
                  child: const Text('Submit'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildEditableRow(String importType, dynamic row, int index) {
    // Controllers are stored per row instance
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '${index + 1}.',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
          Expanded(
            child: switch (importType) {
              'students' => _studentRowPreview(row as StagedStudentRow),
              'courses' => _courseRowPreview(row as StagedCourseRow),
              'grades' => _gradeRowPreview(row as StagedGradeRow),
              _ => const SizedBox.shrink(),
            },
          ),
        ],
      ),
    );
  }

  Widget _studentRowPreview(StagedStudentRow s) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _previewField(s.studentId, 90),
          _previewField(s.fullName, 120),
          _previewField(s.department, 100),
          _previewField(s.batch, 50),
          _previewField(s.phone, 100),
          _previewField(s.ageStr, 40),
          _previewField(s.sex, 60),
        ],
      ),
    );
  }

  Widget _courseRowPreview(StagedCourseRow c) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _previewField(c.courseCode, 90),
          _previewField(c.courseTitle, 120),
          _previewField(c.creditHoursStr, 40),
          _previewField(c.instructor, 100),
          _previewField(c.semester, 80),
          _previewField(c.department, 100),
        ],
      ),
    );
  }

  Widget _gradeRowPreview(StagedGradeRow g) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _previewField(g.studentId, 90),
          _previewField(g.courseCode, 90),
          _previewField(g.midStr, 40),
          _previewField(g.assignmentStr, 40),
          _previewField(g.finalStr, 40),
          _previewField(g.semester, 80),
        ],
      ),
    );
  }

  Widget _previewField(String value, double width) {
    return Container(
      width: width,
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Text(
        value,
        style: const TextStyle(fontSize: 11),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  // ─── HELPERS ────────────────────────────────────────────────
}
