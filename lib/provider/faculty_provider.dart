import 'package:flutter/material.dart';
import 'package:student_frontend/models/faculty_model.dart';
import 'package:student_frontend/services/faculty_service.dart';

class FacultyProvider extends ChangeNotifier {
  List<Faculty> _faculties = [];
  bool _isLoading = false;
  String? _error;

  String _searchQuery = '';
  String _selectedSubject = 'All';
  String _selectedQualification = 'All';
  String _selectedCertification = 'All';

  List<Faculty> get faculties => _faculties;
  bool get isLoading => _isLoading;
  String? get error => _error;

  String get searchQuery => _searchQuery;
  String get selectedSubject => _selectedSubject;
  String get selectedQualification => _selectedQualification;
  String get selectedCertification => _selectedCertification;

  List<Faculty> get filteredFaculties {
    return _faculties.where((faculty) {
      // Search text filter
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchesName = faculty.name.toLowerCase().contains(query);
        final matchesQual = faculty.qualification.toLowerCase().contains(query);
        final matchesDesig = (faculty.designation ?? '').toLowerCase().contains(query);
        final matchesSubj = faculty.subjects.any((s) => s.toLowerCase().contains(query));
        final matchesCollege = (faculty.ugCollege ?? '').toLowerCase().contains(query) ||
            (faculty.pgCollege ?? '').toLowerCase().contains(query);
        final matchesCerts = faculty.certifications.any((c) => c.toLowerCase().contains(query));

        if (!matchesName &&
            !matchesQual &&
            !matchesDesig &&
            !matchesSubj &&
            !matchesCollege &&
            !matchesCerts) {
          return false;
        }
      }

      // Subject Filter
      if (_selectedSubject != 'All') {
        final hasSubject = faculty.subjects.any((s) =>
            s.toLowerCase().contains(_selectedSubject.toLowerCase()) ||
            _selectedSubject.toLowerCase().contains(s.toLowerCase()));
        if (!hasSubject) return false;
      }

      // Qualification Filter
      if (_selectedQualification != 'All') {
        if (!faculty.qualification.toLowerCase().contains(_selectedQualification.toLowerCase())) {
          return false;
        }
      }

      // Certification Filter
      if (_selectedCertification != 'All') {
        final hasCert = faculty.certifications.any((c) =>
            c.toLowerCase().contains(_selectedCertification.toLowerCase()));
        final hasAddCert = (faculty.additionalCertifications ?? '')
            .toLowerCase()
            .contains(_selectedCertification.toLowerCase());
        if (!hasCert && !hasAddCert) return false;
      }

      return true;
    }).toList();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setSelectedSubject(String subject) {
    _selectedSubject = subject;
    notifyListeners();
  }

  void setSelectedQualification(String qualification) {
    _selectedQualification = qualification;
    notifyListeners();
  }

  void setSelectedCertification(String certification) {
    _selectedCertification = certification;
    notifyListeners();
  }

  void resetFilters() {
    _searchQuery = '';
    _selectedSubject = 'All';
    _selectedQualification = 'All';
    _selectedCertification = 'All';
    notifyListeners();
  }

  Future<void> fetchFaculties({bool forceRefresh = false}) async {
    if (!forceRefresh && _faculties.isNotEmpty) return;
    if (_isLoading) return;

    if (_faculties.isEmpty) {
      _isLoading = true;
      _error = null;
      notifyListeners();
    }

    try {
      final liveList = await FacultyService().getFacultyList();
      if (liveList.isNotEmpty) {
        _faculties = liveList;
      } else if (_faculties.isEmpty) {
        _faculties = _defaultFaculties;
      }
    } catch (e) {
      debugPrint('FacultyProvider.fetchFaculties error: $e');
      _error = e.toString();
      if (_faculties.isEmpty) {
        _faculties = _defaultFaculties;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Fetches details for an individual faculty member without requiring authentication.
  Future<Faculty?> fetchFacultyDetails(String id) async {
    try {
      final faculty = await FacultyService().getFacultyById(id);
      return faculty;
    } catch (e) {
      debugPrint('FacultyProvider.fetchFacultyDetails error: $e');
      rethrow;
    }
  }

  static const List<Faculty> _defaultFaculties = [
        Faculty(
          id: '1',
          name: 'Dr. Liza K.B',
          qualification: 'MD',
          additionalCertifications: 'NTET',
          ugCollege: 'GHMC Calicut',
          pgCollege: 'NHRIMH Kottayam',
          subjects: ['Surgery', 'Practice of Medicine (PM)'],
          designation: 'Private Practitioner',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes'],
          tags: ['Surgery', 'PM', 'NTET'],
          experienceYears: 10,
          studentsCount: 4200,
        ),
        Faculty(
          id: '2',
          name: 'Lakshmi KU',
          qualification: 'BHMS',
          ugCollege: 'Government Homoeopathic Medical College, Kozhikode',
          pgCollege: 'Government Homoeopathic Medical College, Kozhikode',
          subjects: ['Materia Medica', 'Practice of Medicine (PM)'],
          designation: 'PG Scholar',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes'],
          tags: ['Materia Medica', 'PM'],
          experienceYears: 6,
          studentsCount: 2800,
        ),
        Faculty(
          id: '3',
          name: 'Dr. Minu Mumthas MA',
          qualification: 'MD',
          additionalCertifications: 'PGDC in Nutrition and Dietetics',
          ugCollege: 'GHMC Kozhikode',
          pgCollege: 'GHMC Kozhikode',
          subjects: ['Materia Medica', 'Anatomy'],
          designation: 'Resident Materia Medica',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          tags: ['Materia Medica', 'Anatomy'],
          experienceYears: 7,
          studentsCount: 3100,
        ),
        Faculty(
          id: '4',
          name: 'Dr. Anagha B Joseph',
          qualification: 'MD',
          ugCollege: 'ANSS HMC Kottayam',
          pgCollege: 'GHMC Kadapa',
          subjects: ['Pharmacy', 'FMT'],
          designation: 'MD Scholar',
          certifications: ['AIAPGET'],
          courses: ['Conceptual UG Classes'],
          tags: ['Pharmacy', 'FMT'],
          experienceYears: 5,
          studentsCount: 2100,
        ),
        Faculty(
          id: '5',
          name: 'Dr. Zulfa S',
          qualification: 'MD',
          additionalCertifications:
              'NTET Qualified (83 Marks) · KUHS MD – Practice of Medicine (University 1st Rank Holder)',
          ugCollege: 'GHMCT, Thiruvananthapuram',
          pgCollege: 'GHMCT, Thiruvananthapuram',
          subjects: ['Anatomy', 'Physiology', 'Pathology', 'Gynec & Obs', 'Practice of Medicine (PM)'],
          designation: 'Gold Medalist & University 1st Rank Holder',
          certifications: ['AIAPGET', 'NTET'],
          courses: ['Conceptual UG Classes'],
          tags: ['Pathology', 'Gynec & Obs', 'Rank 1'],
          experienceYears: 8,
          studentsCount: 5400,
        ),
        Faculty(
          id: '6',
          name: 'Dr. Likhi Prasannan',
          qualification: 'MD',
          additionalCertifications: 'MSc Psychology, PG Diploma in Counselling Psychology',
          ugCollege: 'ANSS HMC, Kottayam',
          pgCollege: 'NIH, Kolkata',
          subjects: ['Organon', 'Gynec & Obs'],
          designation: "Assistant Professor, Organon, Alva's Homoeo Medical College, Mangalore",
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes'],
          tags: ['Organon', 'Gynec & Obs', 'Asst. Prof'],
          experienceYears: 11,
          studentsCount: 6200,
        ),
        Faculty(
          id: '7',
          name: 'Dr. Harsha M',
          qualification: 'MD',
          additionalCertifications: 'NTET',
          ugCollege: 'ANSS Homoeopathic Medical College, Kottayam',
          pgCollege: 'GHMC, Trivandrum',
          subjects: [
            'Materia Medica',
            'Organon',
            'Pathology',
            'Surgery',
            'Gynec & Obs',
            'Practice of Medicine (PM)'
          ],
          designation: 'Medical Officer, National AYUSH Mission, GDHH Kanhangad, Kasaragod',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes', 'Clinical Sessions'],
          tags: ['Materia Medica', 'Surgery', 'NAM MO'],
          experienceYears: 12,
          studentsCount: 7800,
        ),
        Faculty(
          id: '8',
          name: 'Dr. C. Soma Sureshan',
          qualification: 'MD',
          ugCollege: 'Alvas Homoeopathic Medical College',
          pgCollege: 'GHMC, Trivandrum',
          subjects: ['Gynec & Obs'],
          designation: 'Medical Officer, NHM Kannur',
          certifications: ['AIAPGET'],
          tags: ['Gynec & Obs', 'NHM MO'],
          experienceYears: 9,
          studentsCount: 3600,
        ),
        Faculty(
          id: '9',
          name: 'Afiya Alloor',
          qualification: 'MD',
          ugCollege: 'GHMC Calicut',
          pgCollege: 'GHMC Calicut',
          subjects: ['Repertory', 'Surgery', 'SPM'],
          designation: 'Medical Officer, NAM',
          certifications: ['KPSC', 'AIAPGET'],
          courses: ['Conceptual UG Classes', 'Clinical Sessions', 'Food Safety Officer'],
          tags: ['Repertory', 'Surgery', 'SPM'],
          experienceYears: 8,
          studentsCount: 4100,
        ),
        Faculty(
          id: '10',
          name: 'Bhavya Lakshmi V S',
          qualification: 'MD',
          additionalCertifications: 'NTET Certified',
          ugCollege: 'GHMC Kozhikode',
          pgCollege: 'NIH Kolkata',
          subjects: ['Physiology', 'FMT', 'Practice of Medicine (PM)'],
          designation: 'Private Practitioner',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes', 'Clinical Sessions'],
          tags: ['Physiology', 'FMT', 'PM'],
          experienceYears: 8,
          studentsCount: 3900,
        ),
        Faculty(
          id: '11',
          name: 'Dr. Ria Grace Devasia',
          qualification: 'MD',
          ugCollege: 'Father Muller Homoeopathic Medical College',
          pgCollege: 'Sarada Krishna Homoeopathic Medical College',
          subjects: ['Physiology', 'Pathology', 'Surgery', 'Gynec & Obs', 'Practice of Medicine (PM)'],
          designation: 'MD Paediatrics – Part 2',
          certifications: ['KPSC', 'AIAPGET'],
          courses: ['Conceptual UG Classes', 'Clinical Sessions'],
          tags: ['Pathology', 'Surgery', 'Pediatrics'],
          experienceYears: 7,
          studentsCount: 3400,
        ),
        Faculty(
          id: '12',
          name: 'Dr. K Madhavi Priyanka',
          qualification: 'MD',
          additionalCertifications: 'National Homoeopathy Research Insights in Mental Health',
          ugCollege: 'Dr Padiar Memorial Homoeopathy Medical College',
          subjects: ['Mental Health Research', 'Clinical Homeopathy'],
          designation: 'Online Consultation & Researcher',
          certifications: ['AIAPGET'],
          tags: ['Mental Health', 'Research'],
          experienceYears: 6,
          studentsCount: 2200,
        ),
        Faculty(
          id: '13',
          name: 'Anju Ramachandran',
          qualification: 'MD',
          ugCollege: 'Govt. Homoeopathic Medical College, Kozhikode',
          pgCollege:
              'Mahesh Bhattacharya Homoeopathic Medical College and Hospital, Howrah, West Bengal',
          subjects: ['Materia Medica', 'Practice of Medicine (PM)'],
          designation: 'BHMS MD Scholar',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes', 'Clinical Sessions'],
          tags: ['Materia Medica', 'PM'],
          experienceYears: 6,
          studentsCount: 2700,
        ),
        Faculty(
          id: '14',
          name: 'Dr. Fitha P',
          qualification: 'MD',
          ugCollege: 'GHMC Calicut',
          pgCollege: 'GHMC Trivandrum',
          subjects: ['Repertory'],
          designation: 'Consultant Physician',
          certifications: ['KPSC', 'AIAPGET'],
          tags: ['Repertory', 'Consultant'],
          experienceYears: 7,
          studentsCount: 2900,
        ),
        Faculty(
          id: '15',
          name: 'Dr. Fathima N.M',
          qualification: 'MD',
          additionalCertifications: 'NTET – 75 Marks',
          ugCollege: 'GHMC Calicut',
          pgCollege: 'GHMC Calicut',
          subjects: ['Materia Medica', 'Practice of Medicine (PM)'],
          designation: 'BHMS, MD Physician',
          certifications: ['AIAPGET', 'NTET'],
          courses: ['Conceptual UG Classes'],
          tags: ['Materia Medica', 'PM', 'NTET'],
          experienceYears: 6,
          studentsCount: 2600,
        ),
        Faculty(
          id: '16',
          name: 'Dr. Anna Alex',
          qualification: 'MD',
          additionalCertifications: 'MSc Psychology',
          ugCollege: 'GHMC Calicut',
          pgCollege: 'NHRIMH Kottayam',
          subjects: ['Anatomy', 'Pathology', 'Practice of Medicine (PM)'],
          designation: 'MD Physician',
          certifications: ['KPSC', 'AIAPGET'],
          courses: ['Conceptual UG Classes'],
          tags: ['Anatomy', 'Pathology', 'Psychology'],
          experienceYears: 8,
          studentsCount: 3800,
        ),
        Faculty(
          id: '17',
          name: 'Dr. Naseeba Abdul Majeed',
          qualification: 'BHMS',
          additionalCertifications: 'MSc CFT',
          ugCollege: 'GHMC Calicut',
          subjects: ['Materia Medica', 'Gynec & Obs', 'SPM'],
          designation: 'Clinical Practitioner',
          certifications: ['AIAPGET'],
          courses: ['Conceptual UG Classes'],
          tags: ['Materia Medica', 'Gynec & Obs', 'SPM'],
          experienceYears: 7,
          studentsCount: 2500,
        ),
        Faculty(
          id: '18',
          name: 'Sana Shaleena',
          qualification: 'MD',
          ugCollege: 'JIMS Homoeopathic Medical College and Hospital, Hyderabad',
          pgCollege: 'JSPS Homoeopathic Medical College, Hyderabad',
          subjects: ['Repertory', 'Physiology', 'Pathology', 'Gynec & Obs', 'Practice of Medicine (PM)'],
          designation: 'MD Physician',
          courses: ['Conceptual UG Classes'],
          tags: ['Physiology', 'Pathology', 'Repertory'],
          experienceYears: 6,
          studentsCount: 2900,
        ),
        Faculty(
          id: '19',
          name: 'Najeeba P',
          qualification: 'MD',
          ugCollege: 'GHMC',
          pgCollege: 'GHMC',
          subjects: ['Materia Medica', 'Pharmacy', 'FMT', 'Surgery'],
          designation: 'NAM Medical Officer',
          certifications: ['KPSC', 'AIAPGET'],
          tags: ['Materia Medica', 'Surgery', 'NAM MO'],
          experienceYears: 8,
          studentsCount: 3700,
        ),
        Faculty(
          id: '20',
          name: 'Dr. Aparna C E',
          qualification: 'MD',
          ugCollege: 'Govt. Homoeopathic Medical College, Calicut',
          pgCollege: 'JSPS Govt. Homoeopathic Medical College, Telangana',
          subjects: [
            'Materia Medica',
            'Repertory',
            'Physiology',
            'Gynec & Obs',
            'Practice of Medicine (PM)'
          ],
          designation: 'BHMS, MD Scholar (3rd Year)',
          certifications: ['KPSC', 'AIAPGET'],
          courses: ['Conceptual UG Classes'],
          tags: ['Materia Medica', 'Repertory', 'Gynec & Obs'],
          experienceYears: 6,
          studentsCount: 3100,
        ),
        Faculty(
          id: '21',
          name: 'Sneha K.V.',
          qualification: 'BHMS',
          additionalCertifications:
              'PG Diploma in Counselling Psychology · PG Diploma in Facial Aesthetics & Clinical Cosmetology · Certified Oncology Nutritionist',
          ugCollege: 'Fr Muller Homoeopathic Medical College',
          pgCollege: 'Prathyasha',
          subjects: ['Surgery', 'Gynec & Obs', 'Practice of Medicine (PM)', 'SPM'],
          designation: 'BHMS Physician & Cosmetology Specialist',
          courses: ['Conceptual UG Classes', 'Clinical Sessions'],
          tags: ['Surgery', 'Cosmetology', 'Nutrition'],
          experienceYears: 8,
          studentsCount: 3500,
        ),
        Faculty(
          id: '22',
          name: 'Sireesha Kanda',
          qualification: 'MD',
          additionalCertifications: 'CCPH',
          ugCollege: 'MNR University',
          pgCollege: 'JSPS Govt College',
          subjects: ['Repertory', 'Physiology', 'FMT', 'Gynec & Obs'],
          designation: 'MD Physician',
          courses: ['Conceptual UG Classes'],
          tags: ['Repertory', 'Physiology', 'CCPH'],
          experienceYears: 7,
          studentsCount: 2800,
        ),
        Faculty(
          id: '23',
          name: 'Nandini',
          qualification: 'BHMS',
          additionalCertifications: 'Post Graduate Diploma in Counselling Psychology (PGDCP)',
          ugCollege: 'ANSS HMC Kottayam',
          subjects: [
            'Materia Medica',
            'Repertory',
            'Pharmacy',
            'FMT',
            'Pathology',
            'Surgery',
            'Gynec & Obs',
            'SPM'
          ],
          designation: 'BHMS & PGDCP Specialist',
          certifications: ['KPSC'],
          tags: ['Materia Medica', 'Pathology', 'Psychology'],
          experienceYears: 7,
          studentsCount: 3300,
        ),
        Faculty(
          id: '24',
          name: 'Mamatha Mohan',
          qualification: 'MD',
          additionalCertifications: 'NTET',
          ugCollege: 'GHMC Kozhikode',
          pgCollege: 'NHRIMH',
          subjects: ['Practice of Medicine (PM)'],
          designation: 'MD Physician',
          certifications: ['KPSC', 'AIAPGET'],
          tags: ['PM', 'NTET', 'KPSC'],
          experienceYears: 8,
          studentsCount: 3200,
        ),
        Faculty(
          id: '25',
          name: 'Dr. Chinchu B',
          qualification: 'MD',
          ugCollege: 'GHMC Kozhikode',
          pgCollege: 'GHMC Trivandrum',
          subjects: ['Organon', 'Anatomy', 'Practice of Medicine (PM)'],
          designation: 'Assistant Professor',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes'],
          tags: ['Organon', 'Anatomy', 'Asst. Professor'],
          experienceYears: 10,
          studentsCount: 5100,
        ),
        Faculty(
          id: '26',
          name: 'Dr. Poornima E',
          qualification: 'MD',
          additionalCertifications: 'NTET',
          ugCollege: 'GHMC Calicut',
          pgCollege: 'GHMC Calicut',
          subjects: ['Materia Medica'],
          designation: 'MD Physician',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes'],
          tags: ['Materia Medica', 'NTET', 'UPSC'],
          experienceYears: 9,
          studentsCount: 4600,
        ),
        Faculty(
          id: '27',
          name: 'Anjumol K.K',
          qualification: 'MD',
          ugCollege: 'ANSS HMC Kottayam',
          pgCollege: 'NHRIMH Kottayam',
          subjects: ['Practice of Medicine (PM)'],
          designation: 'Assistant Professor, Martin HMC, Coimbatore',
          certifications: ['AIAPGET'],
          tags: ['PM', 'Asst. Professor'],
          experienceYears: 9,
          studentsCount: 4400,
        ),
        Faculty(
          id: '28',
          name: 'Dr. Sai Deekshita',
          qualification: 'BHMS',
          additionalCertifications:
              'Certificate of Completion in Healthcare Management Assessment',
          ugCollege: 'Government Homoeopathic Medical College, Kadapa',
          subjects: [
            'Materia Medica',
            'Organon',
            'Pharmacy',
            'Physiology',
            'FMT',
            'Gynec & Obs'
          ],
          designation: 'Consultant Doctor',
          courses: ['Conceptual UG Classes'],
          tags: ['Materia Medica', 'Organon', 'Physiology'],
          experienceYears: 6,
          studentsCount: 2600,
        ),
        Faculty(
          id: '29',
          name: 'Dr. Vidyamol Viswambharan',
          qualification: 'BHMS',
          additionalCertifications: 'MBBS',
          ugCollege: 'Government Homoeopathic Medical College, Calicut',
          subjects: ['Gynec & Obs'],
          designation: 'Medical Officer – CMID',
          certifications: ['KPSC', 'UPSC'],
          courses: ['Conceptual UG Classes'],
          tags: ['Gynec & Obs', 'MBBS', 'CMID MO'],
          experienceYears: 11,
          studentsCount: 5800,
        ),
        Faculty(
          id: '30',
          name: 'Bidinya Das K',
          qualification: 'MD',
          additionalCertifications: 'NTET',
          ugCollege: 'GHMC Trivandrum',
          pgCollege: 'NHRIMH',
          subjects: ['Practice of Medicine (PM)'],
          designation: 'Private Practitioner',
          certifications: ['KPSC'],
          tags: ['PM', 'NTET', 'KPSC'],
          experienceYears: 7,
          studentsCount: 2900,
        ),
        Faculty(
          id: '31',
          name: 'Dr. Keerthy P V',
          qualification: 'MD',
          additionalCertifications: 'Diploma in Yoga',
          ugCollege: 'SKHMC, Kanyakumari',
          pgCollege: 'NHRIMH, Kottayam',
          subjects: ['Practice of Medicine (PM)'],
          designation: 'Assistant Professor, Dept. of Psychiatry, SKHMC',
          certifications: ['KPSC', 'AIAPGET'],
          tags: ['PM', 'Psychiatry', 'Asst. Professor'],
          experienceYears: 10,
          studentsCount: 4900,
        ),
        Faculty(
          id: '32',
          name: 'Shonima V',
          qualification: 'MD',
          ugCollege: 'GHMC Kozhikode',
          pgCollege: 'GHMC Hyderabad',
          subjects: ['Materia Medica', 'Organon', 'Pharmacy'],
          designation: 'MD Scholar',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes'],
          tags: ['Materia Medica', 'Organon', 'Pharmacy'],
          experienceYears: 6,
          studentsCount: 2700,
        ),
        Faculty(
          id: '33',
          name: 'Roopa T Bhuvan',
          qualification: 'MD',
          pgCollege: 'DPMHMC / FMHMC',
          subjects: ['Anatomy', 'Physiology', 'Biochemistry', 'Pathology'],
          designation: 'Medical Officer',
          certifications: ['KPSC', 'AIAPGET', 'UPSC'],
          courses: ['Conceptual UG Classes'],
          tags: ['Anatomy', 'Physiology', 'Biochemistry'],
          experienceYears: 8,
          studentsCount: 3600,
        ),
        Faculty(
          id: '34',
          name: 'Nidhi Shenoi',
          qualification: 'MD',
          ugCollege: 'Dr Padiyar Memorial Homoeopathic Medical College',
          pgCollege: 'NHRIMH',
          subjects: ['Physiology', 'Surgery', 'Practice of Medicine (PM)'],
          designation: 'Medical Officer',
          certifications: ['KPSC', 'AIAPGET'],
          tags: ['Physiology', 'Surgery', 'PM'],
          experienceYears: 8,
          studentsCount: 3800,
        ),
      ];
}