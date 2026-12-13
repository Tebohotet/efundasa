/// CAPS (Curriculum and Assessment Policy Statement) helpers for tagging courses.
///
/// The subject list is a convenience for typing, not a rule: teachers can type any subject,
/// because schools also run their own and non-CAPS courses. Check names with the school.
class CapsData {
  const CapsData._();

  static const grades = ['R', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12'];
  static const terms = ['1', '2', '3', '4'];

  static const phases = {
    'Foundation': 'Foundation Phase (Grade R–3)',
    'Intermediate': 'Intermediate Phase (Grade 4–6)',
    'Senior': 'Senior Phase (Grade 7–9)',
    'FET': 'FET Phase (Grade 10–12)',
  };

  /// The phase a grade belongs to.
  static String? phaseOf(String? grade) => switch (grade) {
        'R' || '1' || '2' || '3' => 'Foundation',
        '4' || '5' || '6' => 'Intermediate',
        '7' || '8' || '9' => 'Senior',
        '10' || '11' || '12' => 'FET',
        _ => null,
      };

  /// Suggestions shown while typing a subject.
  static const subjects = [
    // Common across phases
    'Mathematics', 'Life Skills', 'Life Orientation',
    'English Home Language', 'English First Additional Language',
    'Afrikaans Huistaal', 'Afrikaans Eerste Addisionele Taal',
    'isiZulu Home Language', 'isiXhosa Home Language', 'Sesotho Home Language',
    'Setswana Home Language', 'Sepedi Home Language',
    // Intermediate and Senior
    'Natural Sciences and Technology', 'Natural Sciences', 'Social Sciences', 'Technology',
    'Economic and Management Sciences', 'Creative Arts',
    // FET
    'Mathematical Literacy', 'Technical Mathematics', 'Physical Sciences', 'Life Sciences',
    'Accounting', 'Business Studies', 'Economics', 'Geography', 'History',
    'Computer Applications Technology', 'Information Technology', 'Engineering Graphics and Design',
    'Agricultural Sciences', 'Tourism', 'Consumer Studies',
  ];
}
