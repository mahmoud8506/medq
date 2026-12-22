import 'dart:convert';
import 'dart:typed_data';

import 'backend.dart';

/// Demo content for a CMS 241 (Obstetrics & Gynaecology) course, so the app is
/// usable the first time it opens. Everything here is sample data the owner can
/// edit or delete.
class SeedModule {
  final String code, name, color, description;
  final List<String> topics;
  const SeedModule(this.code, this.name, this.color, this.description, this.topics);
}

class SeedQ {
  final String module, topic, type, text;
  final String? textAr;
  final List<String>? options;
  final int? correct;
  final String? explanation;
  final String difficulty, bloom;
  final double marks;
  final int used;
  final String? caseText, modelAnswer, rubric;
  final List<String>? subparts;
  const SeedQ({
    required this.module,
    required this.topic,
    required this.type,
    required this.text,
    this.textAr,
    this.options,
    this.correct,
    this.explanation,
    this.difficulty = 'medium',
    this.bloom = 'Understand',
    this.marks = 1,
    this.used = 0,
    this.caseText,
    this.modelAnswer,
    this.rubric,
    this.subparts,
  });
}

const seedModules = <SeedModule>[
  SeedModule('ANC', 'Antenatal Care', '#4F46E5',
      'Routine antenatal care, hypertensive disorders, diabetes and fetal surveillance.',
      ['Booking visit', 'Hypertensive disorders', 'Diabetes in pregnancy', 'Multiple pregnancy', 'Fetal surveillance', 'Prenatal screening']),
  SeedModule('L&D', 'Labour & Delivery', '#0D9488',
      'Normal and abnormal labour, fetal monitoring, operative delivery and postpartum haemorrhage.',
      ['First stage', 'Second stage', 'Fetal monitoring', 'Operative delivery', 'Postpartum haemorrhage', 'Caesarean section', 'Obstructed labour']),
  SeedModule('GYN-ONC', 'Gynecologic Oncology', '#B45309',
      'Cervical, ovarian, endometrial and vulval cancer, and gestational trophoblastic disease.',
      ['Cervical screening', 'Ovarian masses', 'Endometrial cancer', 'Vulvar cancer', 'Gestational trophoblastic disease', 'Staging']),
  SeedModule('REI', 'Reproductive Endocrinology', '#7C3AED',
      'PCOS, infertility work-up, ovulation induction and assisted reproduction.',
      ['PCOS', 'Infertility workup', 'Ovulation induction', 'Hyperprolactinaemia', 'Thyroid and fertility', 'IVF']),
  SeedModule('MENO', 'Menopause & HRT', '#DB2777',
      'Menopause physiology, vasomotor symptoms, HRT regimens and bone health.',
      ['Menopause physiology', 'Vasomotor symptoms', 'HRT regimens', 'Osteoporosis', 'HRT risks']),
  SeedModule('CONTRA', 'Contraception & Planning', '#2563EB',
      'Combined and progestogen-only methods, LARC, emergency contraception and sterilisation.',
      ['Combined pill', 'Progestogen-only methods', 'LARC', 'Emergency contraception', 'Sterilisation']),
];

const seedQuestions = <SeedQ>[
  // ---------------- ANC ----------------
  SeedQ(
    module: 'ANC', topic: 'Booking visit', type: 'mcq',
    text: 'A woman books at 9 weeks of gestation. Which of the following is the most important routine investigation at the booking visit?',
    options: ['Oral glucose tolerance test', 'Full blood count, blood group and rhesus status', 'Cervical length measurement', '24-hour ambulatory blood pressure', 'Serum CA-125'],
    correct: 1, difficulty: 'easy', bloom: 'Remember', marks: 1, used: 4,
    explanation: 'Booking bloods (FBC, group and Rh, rubella, syphilis, HIV, hepatitis B) and urinalysis identify anaemia, isoimmunisation and treatable infection early enough to act on them.',
  ),
  SeedQ(
    module: 'ANC', topic: 'Booking visit', type: 'mcq',
    text: 'A woman had a previous pregnancy affected by a neural tube defect. What folic acid dose should she take in the next pregnancy?',
    textAr: 'سيدة سبق أن أنجبت طفلاً مصاباً بعيب في الأنبوب العصبي. ما جرعة حمض الفوليك المناسبة في الحمل القادم؟',
    options: ['400 micrograms daily from booking', '5 mg daily from 3 months before conception until 12 weeks', '1 mg daily from 12 weeks onwards', '5 mg daily throughout pregnancy', 'No supplement is needed'],
    correct: 1, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 2,
    explanation: 'Women with a previous NTD-affected pregnancy need 5 mg daily, started at least one month before conception and continued to the end of the first trimester.',
  ),
  SeedQ(
    module: 'ANC', topic: 'Hypertensive disorders', type: 'tf',
    text: 'Low-dose aspirin (75-150 mg) started before 16 weeks reduces the risk of pre-eclampsia in women at high risk.',
    options: ['True', 'False'], correct: 0, difficulty: 'easy', bloom: 'Understand', marks: 1, used: 3,
    explanation: 'Aspirin started before 16 weeks in high-risk women reduces the incidence of early-onset pre-eclampsia by roughly a third.',
  ),
  SeedQ(
    module: 'ANC', topic: 'Hypertensive disorders', type: 'mcq',
    text: 'A woman at 34 weeks has a blood pressure of 165/110 mmHg. Which is the most appropriate first-line agent for acute control?',
    options: ['Enalapril', 'Labetalol', 'Losartan', 'Atenolol', 'Ramipril'],
    correct: 1, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 5,
    explanation: 'Labetalol, hydralazine and nifedipine are the agents used for acute severe hypertension in pregnancy. ACE inhibitors and angiotensin receptor blockers are contraindicated.',
  ),
  SeedQ(
    module: 'ANC', topic: 'Hypertensive disorders', type: 'case',
    text: 'Severe pre-eclampsia at 33 weeks',
    caseText: 'A 29-year-old G2P1 at 33 weeks presents with a two-day history of frontal headache and visual flashes. Blood pressure is 168/112 mmHg, urine protein 2+, platelets 88 x10^9/L, ALT 130 U/L and creatinine 95 micromol/L.',
    subparts: ['What is the diagnosis?', 'What is your immediate management?', 'When and how should the pregnancy be delivered?'],
    modelAnswer: '1) Severe pre-eclampsia with maternal organ involvement (thrombocytopenia and raised transaminases) at 33 weeks.\n2) Admit, control blood pressure with labetalol/hydralazine, give magnesium sulphate for seizure prophylaxis, insert a catheter, strict fluid balance, steroids for fetal lung maturity, and monitor platelets, liver and renal function.\n3) Delivery within 24-48 hours after steroids, by caesarean section if the cervix is unfavourable; earlier if the maternal condition deteriorates.',
    rubric: 'Diagnosis 2 marks. Antihypertensives + magnesium sulphate + monitoring 4 marks. Correct timing and mode of delivery 2 marks. Mention of steroids 2 marks.',
    difficulty: 'hard', bloom: 'Analyze', marks: 10, used: 1,
    explanation: 'Severe features (severe hypertension, symptoms, thrombocytopenia, raised transaminases) define severe pre-eclampsia and mandate delivery after stabilisation and steroids.',
  ),
  SeedQ(
    module: 'ANC', topic: 'Booking visit', type: 'essay',
    text: 'Outline the components of the routine booking (first antenatal) visit.',
    modelAnswer: 'History: obstetric, medical, surgical, family and social history; calculate the expected date of delivery.\nExamination: blood pressure, weight and BMI, general and abdominal examination, pelvic assessment where indicated.\nInvestigations: FBC, blood group and antibodies, rubella immunity, syphilis, HIV, hepatitis B, urinalysis and culture, glucose screening where indicated, dating ultrasound.\nPlan: folic acid, lifestyle advice, screening for aneuploidy, vaccination, and a documented schedule of visits with risk assessment.',
    rubric: 'History 2 marks. Examination 2 marks. Investigations 3 marks. Plan and advice 3 marks.',
    difficulty: 'medium', bloom: 'Understand', marks: 10, used: 2,
    explanation: 'A structured history, examination, investigation set and documented plan is what the booking visit is for.',
  ),
  SeedQ(
    module: 'ANC', topic: 'Fetal surveillance', type: 'mcq',
    text: 'On cardiotocography, which feature is most suggestive of fetal hypoxaemia?',
    options: ['Baseline of 140 bpm', 'Variability of 12 bpm', 'Repetitive late decelerations', 'Two accelerations in 20 minutes', 'Early decelerations'],
    correct: 2, difficulty: 'medium', bloom: 'Analyze', marks: 1, used: 3,
    explanation: 'Repetitive late decelerations reflect uteroplacental insufficiency and are a pathological feature requiring action.',
  ),
  SeedQ(
    module: 'ANC', topic: 'Diabetes in pregnancy', type: 'mcq',
    text: 'A woman with a history of gestational diabetes in a previous pregnancy should be offered an oral glucose tolerance test at:',
    options: ['10-14 weeks', '16-18 weeks', '24-28 weeks', '32-34 weeks', '36 weeks'],
    correct: 2, difficulty: 'easy', bloom: 'Remember', marks: 1,
    explanation: 'Screening for gestational diabetes is offered at 24-28 weeks, earlier if there is a strong risk profile.',
  ),

  // ---------------- L&D ----------------
  SeedQ(
    module: 'L&D', topic: 'Postpartum haemorrhage', type: 'mcq',
    text: 'The commonest cause of primary postpartum haemorrhage is:',
    options: ['Genital tract trauma', 'Uterine atony', 'Retained placenta', 'Coagulopathy', 'Uterine inversion'],
    correct: 1, difficulty: 'easy', bloom: 'Remember', marks: 1, used: 6,
    explanation: 'Uterine atony accounts for about 70 per cent of primary postpartum haemorrhage; the four Ts are tone, trauma, tissue and thrombin.',
  ),
  SeedQ(
    module: 'L&D', topic: 'Postpartum haemorrhage', type: 'mcq',
    text: 'Active management of the third stage of labour consists of:',
    options: ['Expectant management with a oxytocin infusion after delivery', 'A prophylactic uterotonic, controlled cord traction and uterine massage', 'Immediate manual removal of the placenta', 'Prophylactic antibiotics and ergometrine', 'Delayed cord clamping alone'],
    correct: 1, difficulty: 'easy', bloom: 'Understand', marks: 1, used: 3,
    explanation: 'Active management is a prophylactic uterotonic, controlled cord traction and uterine massage; it reduces postpartum haemorrhage compared with expectant management.',
  ),
  SeedQ(
    module: 'L&D', topic: 'Obstructed labour', type: 'tf',
    text: 'Shoulder dystocia is managed first with the McRoberts manoeuvre and suprapubic pressure.',
    options: ['True', 'False'], correct: 0, difficulty: 'easy', bloom: 'Apply', marks: 1, used: 4,
    explanation: 'McRoberts (hyperflexed maternal hips) with suprapubic pressure resolves most shoulder dystocia; episiotomy and internal manoeuvres follow if needed.',
  ),
  SeedQ(
    module: 'L&D', topic: 'Postpartum haemorrhage', type: 'essay',
    text: 'Describe the stepwise management of atonic postpartum haemorrhage.',
    modelAnswer: 'Call for help and resuscitate: airway, breathing, circulation, two large-bore cannulae, crystalloids and blood products, catheter and monitoring.\nUterotonics: oxytocin infusion, ergometrine, carboprost and misoprostol.\nMechanical: bimanual uterine massage and compression, balloon tamponade.\nSurgical: brace suture, uterine artery ligation, hysterectomy as a last resort.\nCorrect coagulopathy and treat the cause; document and debrief.',
    rubric: 'Resuscitation 2 marks. Uterotonics in the right order 3 marks. Mechanical and surgical escalation 3 marks. Coagulopathy and monitoring 2 marks.',
    difficulty: 'medium', bloom: 'Apply', marks: 10, used: 2,
    explanation: 'Management runs in parallel: resuscitate while giving uterotonics, then escalate mechanically and surgically.',
  ),
  SeedQ(
    module: 'L&D', topic: 'Obstructed labour', type: 'mcq',
    text: 'A woman in the second stage has a Bandl ring and a non-reassuring cardiotocograph. The most appropriate management is:',
    options: ['Continue pushing', 'Augment with oxytocin', 'Immediate caesarean delivery', 'Instrumental delivery', 'Await full dilatation'],
    correct: 2, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 2,
    explanation: 'A Bandl ring signals obstructed labour with a risk of rupture; oxytocin is dangerous and delivery must be by caesarean section.',
  ),
  SeedQ(
    module: 'L&D', topic: 'Operative delivery', type: 'mcq',
    text: 'A mid-cavity delivery requires rotation of the fetal head. The most appropriate instrument is:',
    options: ['Neville-Barnes forceps', 'Kielland forceps', 'Ventouse', 'Wrigley forceps', 'Manual rotation alone'],
    correct: 1, difficulty: 'medium', bloom: 'Apply', marks: 1,
    explanation: 'Kielland forceps have a sliding shank and minimal pelvic curve, which allows rotation at mid-cavity.',
  ),
  SeedQ(
    module: 'L&D', topic: 'Fetal monitoring', type: 'case',
    text: 'Prolonged second stage with deep variable decelerations',
    caseText: 'A 30-year-old G3P2 at 41 weeks has been in the second stage for two hours. The cardiotocograph shows deep variable decelerations with slow recovery. The head is at station 0 with caput succedaneum.',
    subparts: ['What is the likely cause of the decelerations?', 'What are your immediate actions?'],
    modelAnswer: '1) Cord compression from a deeply engaged, malpositioned head with caput, in a prolonged second stage.\n2) Stop pushing, reposition the mother, give oxygen and start an intravenous fluid bolus, perform a vaginal examination to assess station and position, and expedite delivery - instrumental delivery if the criteria are met, otherwise caesarean section.',
    rubric: 'Cause 2 marks. Intrauterine resuscitation 3 marks. Assessment 2 marks. Expedited delivery 3 marks.',
    difficulty: 'hard', bloom: 'Analyze', marks: 10, used: 1,
  ),

  // ---------------- GYN-ONC ----------------
  SeedQ(
    module: 'GYN-ONC', topic: 'Cervical screening', type: 'mcq',
    text: 'The commonest histological type of cervical cancer is:',
    options: ['Adenocarcinoma', 'Squamous cell carcinoma', 'Small cell carcinoma', 'Melanoma', 'Lymphoma'],
    correct: 1, difficulty: 'easy', bloom: 'Remember', marks: 1, used: 5,
    explanation: 'About 70-80 per cent of cervical cancers are squamous cell carcinomas arising at the transformation zone.',
  ),
  SeedQ(
    module: 'GYN-ONC', topic: 'Ovarian masses', type: 'mcq',
    text: 'A 45-year-old has a 9 cm complex ovarian cyst and a CA-125 of 480 U/mL. The most appropriate next step is:',
    options: ['Repeat CA-125 in three months', 'Referral to a gynaecologic oncologist for staging surgery', 'Ultrasound-guided aspiration', 'Combined oral contraceptive pill', 'MRI of the pelvis only'],
    correct: 1, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 3,
    explanation: 'A complex mass with a markedly raised CA-125 in this age group is suspicious for malignancy and should be managed in a cancer centre.',
  ),
  SeedQ(
    module: 'GYN-ONC', topic: 'Ovarian masses', type: 'tf',
    text: 'CA-125 is an effective screening test for ovarian cancer in the general population.',
    options: ['True', 'False'], correct: 1, difficulty: 'easy', bloom: 'Understand', marks: 1, used: 2,
    explanation: 'CA-125 lacks the sensitivity and specificity for population screening; it is a marker for monitoring known disease and for triage of a pelvic mass.',
  ),
  SeedQ(
    module: 'GYN-ONC', topic: 'Endometrial cancer', type: 'mcq',
    text: 'Which is the strongest risk factor for endometrioid endometrial carcinoma?',
    options: ['Multiparity', 'Unopposed oestrogen exposure', 'Smoking', 'Combined oral contraceptive use', 'Copper intrauterine device'],
    correct: 1, difficulty: 'easy', bloom: 'Understand', marks: 1, used: 4,
    explanation: 'Unopposed oestrogen - from obesity, PCOS, oestrogen-only HRT or a tamoxifen - drives type I endometrioid carcinoma.',
  ),
  SeedQ(
    module: 'GYN-ONC', topic: 'Endometrial cancer', type: 'essay',
    text: 'A 58-year-old postmenopausal woman presents with vaginal bleeding. Outline your assessment and the principles of management if endometrial cancer is confirmed.',
    modelAnswer: 'Assessment: history and examination, speculum to confirm the bleeding is uterine, pelvic ultrasound for endometrial thickness, then endometrial sampling (pipelle or hysteroscopy and biopsy).\nStaging: MRI pelvis, chest imaging, and tumour markers as indicated.\nManagement: total hysterectomy with bilateral salpingo-oophorectomy, with lymph node assessment; adjuvant radiotherapy or chemotherapy by stage and risk group; progestogens for fertility-sparing treatment in selected atypical hyperplasia.',
    rubric: 'Assessment and sampling 3 marks. Staging 3 marks. Surgical management 2 marks. Adjuvant therapy 2 marks.',
    difficulty: 'medium', bloom: 'Apply', marks: 10, used: 2,
    explanation: 'Postmenopausal bleeding is endometrial cancer until proven otherwise; ultrasound and endometrial sampling are the first steps.',
  ),
  SeedQ(
    module: 'GYN-ONC', topic: 'Gestational trophoblastic disease', type: 'mcq',
    text: 'After suction evacuation of a complete hydatidiform mole, the essential follow-up is:',
    options: ['Serial serum beta-hCG until undetectable', 'Routine hysterectomy', 'A single ultrasound at six weeks', 'Prophylactic chemotherapy for every woman', 'No follow-up is required'],
    correct: 0, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 2,
    explanation: 'Serial beta-hCG detects persistent trophoblastic disease or choriocarcinoma, and reliable contraception is advised until the level is undetectable.',
  ),
  SeedQ(
    module: 'GYN-ONC', topic: 'Staging', type: 'mcq',
    text: 'FIGO stage I endometrial cancer means the tumour is:',
    options: ['Confined to the corpus uteri', 'Invading the cervical stroma', 'Involving the vagina', 'Invading the bladder mucosa', 'Present at distant sites'],
    correct: 0, difficulty: 'medium', bloom: 'Remember', marks: 1,
    explanation: 'Stage I is confined to the corpus; cervical stromal invasion is stage II, and bladder mucosa or distant spread is stage IV.',
  ),
  SeedQ(
    module: 'GYN-ONC', topic: 'Ovarian masses', type: 'case',
    text: 'Ascites and bilateral adnexal masses',
    caseText: 'A 62-year-old presents with abdominal distension and early satiety. Examination shows ascites and bilateral solid-cystic adnexal masses. CA-125 is 1,240 U/mL.',
    subparts: ['What is the most likely diagnosis?', 'Which investigations would you request?', 'Outline the management plan.'],
    modelAnswer: '1) Advanced epithelial ovarian cancer with peritoneal carcinomatosis.\n2) CT chest, abdomen and pelvis; FBC, renal and liver function; CA-125 and CEA; ascitic cytology; tissue diagnosis and BRCA testing.\n3) Multidisciplinary team discussion, primary debulking surgery or neoadjuvant chemotherapy then interval debulking, platinum-based chemotherapy, and genetic counselling.',
    rubric: 'Diagnosis 2 marks. Investigations 4 marks. Management 4 marks.',
    difficulty: 'hard', bloom: 'Analyze', marks: 10, used: 1,
  ),

  // ---------------- REI ----------------
  SeedQ(
    module: 'REI', topic: 'PCOS', type: 'mcq',
    text: 'The Rotterdam criteria diagnose polycystic ovary syndrome when at least two of the following are present:',
    options: ['Obesity, hirsutism and infertility', 'Oligo-ovulation, hyperandrogenism and polycystic ovaries on ultrasound', 'Raised LH, raised FSH and acne', 'Insulin resistance, acanthosis nigricans and obesity', 'Amenorrhoea, galactorrhoea and a raised prolactin'],
    correct: 1, difficulty: 'medium', bloom: 'Remember', marks: 1, used: 4,
    explanation: 'Rotterdam requires two of three: oligo/anovulation, clinical or biochemical hyperandrogenism, and polycystic ovarian morphology, after excluding other causes.',
  ),
  SeedQ(
    module: 'REI', topic: 'Ovulation induction', type: 'mcq',
    text: 'First-line ovulation induction for a woman with PCOS and no other infertility factor is:',
    options: ['Clomiphene citrate', 'Letrozole', 'Gonadotrophins', 'Metformin alone', 'Laparoscopic ovarian drilling'],
    correct: 1, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 3,
    explanation: 'Letrozole gives higher live birth rates than clomiphene in PCOS and is now first line; gonadotrophins and drilling are second line.',
  ),
  SeedQ(
    module: 'REI', topic: 'Infertility workup', type: 'tf',
    text: 'An abnormal semen analysis should be repeated after about three months.',
    options: ['True', 'False'], correct: 0, difficulty: 'easy', bloom: 'Understand', marks: 1, used: 2,
    explanation: 'Spermatogenesis takes about 74 days, so a repeat sample after three months reflects a new cycle and avoids acting on a transient result.',
  ),
  SeedQ(
    module: 'REI', topic: 'Infertility workup', type: 'mcq',
    text: 'The commonest cause of anovulatory infertility is:',
    options: ['Hypogonadotrophic hypogonadism', 'Polycystic ovary syndrome', 'Hyperprolactinaemia', 'Thyroid disease', 'Premature ovarian insufficiency'],
    correct: 1, difficulty: 'easy', bloom: 'Remember', marks: 1, used: 3,
    explanation: 'PCOS is the commonest cause of anovulation, accounting for around 70-80 per cent of anovulatory infertility.',
  ),
  SeedQ(
    module: 'REI', topic: 'Infertility workup', type: 'essay',
    text: 'Outline the initial investigations of a couple who have not conceived after twelve months.',
    modelAnswer: 'Woman: mid-luteal progesterone or ovulation tracking, cycle day 2-5 FSH, LH and oestradiol, AMH where indicated, thyroid function and prolactin, rubella and chlamydia screening, pelvic ultrasound, and tubal patency testing by hysterosalpingography or laparoscopy and dye.\nMan: semen analysis, repeated after three months if abnormal, with endocrine testing if abnormal.\nBoth: history of coital frequency, lifestyle, and screening for infection; genetic testing where indicated.',
    rubric: 'Ovulation assessment 2 marks. Ovarian reserve 2 marks. Tubal assessment 2 marks. Semen analysis 2 marks. Additional screening 2 marks.',
    difficulty: 'medium', bloom: 'Understand', marks: 10, used: 1,
    explanation: 'The work-up answers four questions: is she ovulating, are the tubes patent, is the semen adequate, and is there an endocrine or uterine factor?',
  ),
  SeedQ(
    module: 'REI', topic: 'Hyperprolactinaemia', type: 'mcq',
    text: 'A woman has a prolactin of 3,200 mIU/L and a 6 mm pituitary microadenoma. First-line treatment is:',
    options: ['Transsphenoidal surgery', 'Cabergoline', 'Radiotherapy', 'Bromocriptine only during pregnancy', 'A combined oral contraceptive'],
    correct: 1, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 2,
    explanation: 'Dopamine agonists such as cabergoline shrink prolactinomas and restore ovulation; surgery is reserved for resistance or compression.',
  ),
  SeedQ(
    module: 'REI', topic: 'IVF', type: 'mcq',
    text: 'Hysterosalpingography is best performed:',
    options: ['During menstruation', 'In the follicular phase after bleeding has stopped', 'In the luteal phase', 'At any point in the cycle', 'Only under general anaesthesia'],
    correct: 1, difficulty: 'easy', bloom: 'Understand', marks: 1,
    explanation: 'The follicular phase avoids flushing a possible early pregnancy and gives a clearer view of the cavity and tubes.',
  ),

  // ---------------- MENO ----------------
  SeedQ(
    module: 'MENO', topic: 'Menopause physiology', type: 'mcq',
    text: 'Menopause is defined as:',
    options: ['The final menstrual period', 'Twelve months of amenorrhoea after the final menstrual period', 'An FSH above 30 IU/L', 'Any amenorrhoea after the age of 50', 'An oestradiol below 100 pmol/L'],
    correct: 1, difficulty: 'easy', bloom: 'Remember', marks: 1, used: 5,
    explanation: 'The diagnosis is retrospective: twelve months of amenorrhoea after the last period, unless another cause is found.',
  ),
  SeedQ(
    module: 'MENO', topic: 'HRT risks', type: 'mcq',
    text: 'Which is an absolute contraindication to systemic hormone replacement therapy?',
    options: ['Treated hypertension', 'Previous breast cancer', 'Migraine without aura', 'A family history of osteoporosis', 'Being over the age of 60'],
    correct: 1, difficulty: 'medium', bloom: 'Understand', marks: 1, used: 4,
    explanation: 'A history of breast cancer, oestrogen-dependent malignancy, undiagnosed vaginal bleeding, active VTE or liver disease contraindicate systemic HRT.',
  ),
  SeedQ(
    module: 'MENO', topic: 'HRT regimens', type: 'tf',
    text: 'A woman with an intact uterus needs a progestogen alongside systemic oestrogen to protect the endometrium.',
    options: ['True', 'False'], correct: 0, difficulty: 'easy', bloom: 'Understand', marks: 1, used: 3,
    explanation: 'Unopposed oestrogen causes endometrial hyperplasia and raises the risk of endometrial cancer; a progestogen for at least 12-14 days a month prevents this.',
  ),
  SeedQ(
    module: 'MENO', topic: 'Osteoporosis', type: 'mcq',
    text: 'First-line pharmacological treatment for osteoporosis in a postmenopausal woman is:',
    options: ['Calcium supplementation alone', 'A bisphosphonate', 'Vitamin D alone', 'Testosterone', 'A progestogen'],
    correct: 1, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 2,
    explanation: 'Bisphosphonates reduce fracture risk and are first line; calcium and vitamin D are adjuncts, not treatment on their own.',
  ),
  SeedQ(
    module: 'MENO', topic: 'Vasomotor symptoms', type: 'mcq',
    text: 'The most effective treatment for moderate to severe vasomotor symptoms is:',
    options: ['Lifestyle measures alone', 'Systemic oestrogen, or oestrogen with a progestogen', 'Soy supplements', 'An antidepressant for every woman', 'A progestogen alone'],
    correct: 1, difficulty: 'easy', bloom: 'Understand', marks: 1, used: 4,
    explanation: 'Systemic HRT is the most effective treatment for hot flushes; SSRIs and other non-hormonal options are for women who cannot or will not take HRT.',
  ),
  SeedQ(
    module: 'MENO', topic: 'HRT risks', type: 'essay',
    text: 'Discuss the benefits and risks of hormone replacement therapy with a 52-year-old woman who has troublesome vasomotor symptoms and an intact uterus.',
    modelAnswer: 'Benefits: relief of vasomotor symptoms and urogenital atrophy, improved sleep and quality of life, prevention of bone loss and fracture.\nRisks: venous thromboembolism with oral oestrogen, stroke, breast cancer risk with combined HRT that rises with duration, endometrial hyperplasia if unopposed, and gallbladder disease.\nPlan: assess cardiovascular and breast risk, use transdermal oestrogen where VTE risk exists, add a progestogen, review annually, and use the lowest effective dose for the shortest time that controls symptoms.',
    rubric: 'Benefits 3 marks. Risks 4 marks. Individualised plan and review 3 marks.',
    difficulty: 'hard', bloom: 'Evaluate', marks: 10, used: 1,
    explanation: 'HRT is individualised: the balance of benefit and risk depends on age, route, dose and duration.',
  ),

  // ---------------- CONTRA ----------------
  SeedQ(
    module: 'CONTRA', topic: 'LARC', type: 'mcq',
    text: 'The most effective reversible contraceptive method is:',
    options: ['Combined oral contraceptive', 'A long-acting reversible method such as an implant or intrauterine system', 'Condoms', 'Withdrawal', 'Fertility awareness'],
    correct: 1, difficulty: 'easy', bloom: 'Remember', marks: 1, used: 5,
    explanation: 'Implants and intrauterine methods have failure rates below 1 per 100 woman-years and do not depend on user adherence.',
  ),
  SeedQ(
    module: 'CONTRA', topic: 'Emergency contraception', type: 'mcq',
    text: 'A copper intrauterine device can be inserted for emergency contraception up to:',
    options: ['24 hours after unprotected intercourse', '72 hours', '5 days after unprotected intercourse', '10 days', '2 weeks'],
    correct: 2, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 3,
    explanation: 'The copper IUD is the most effective emergency method and can be fitted up to five days after intercourse, or five days after the earliest expected ovulation.',
  ),
  SeedQ(
    module: 'CONTRA', topic: 'Combined pill', type: 'tf',
    text: 'Combined oral contraceptives are safe to use in a woman with migraine with aura.',
    options: ['True', 'False'], correct: 1, difficulty: 'medium', bloom: 'Apply', marks: 1, used: 4,
    explanation: 'Migraine with aura plus combined hormonal contraception raises the risk of ischaemic stroke; a progestogen-only or non-hormonal method is preferred.',
  ),
  SeedQ(
    module: 'CONTRA', topic: 'Combined pill', type: 'mcq',
    text: 'Which is an absolute contraindication to combined hormonal contraception?',
    options: ['Age 25 years', 'Previous venous thromboembolism', 'Dysmenorrhoea', 'A family history of type 2 diabetes', 'Nulliparity'],
    correct: 1, difficulty: 'easy', bloom: 'Understand', marks: 1, used: 4,
    explanation: 'A previous VTE, known thrombophilia, ischaemic heart disease, stroke or migraine with aura are UKMEC category 4 for combined methods.',
  ),
  SeedQ(
    module: 'CONTRA', topic: 'Progestogen-only methods', type: 'mcq',
    text: 'The progestogen-only implant works mainly by:',
    options: ['Thickening cervical mucus and inhibiting ovulation', 'Causing endometrial shedding every month', 'Blocking the fallopian tubes', 'Killing sperm in the vagina', 'Preventing implantation only'],
    correct: 0, difficulty: 'medium', bloom: 'Understand', marks: 1, used: 2,
    explanation: 'Etonogestrel thickens cervical mucus and suppresses ovulation in most cycles; it also thins the endometrium.',
  ),
  SeedQ(
    module: 'CONTRA', topic: 'Combined pill', type: 'essay',
    text: 'A 35-year-old woman who smokes 15 cigarettes a day requests contraception. Outline your counselling.',
    modelAnswer: 'Assess: smoking load, blood pressure, BMI, migraine history, VTE and family history, and current medication.\nAdvise: combined hormonal contraception is UKMEC category 4 above age 35 with 15 or more cigarettes a day because of cardiovascular risk; offer a progestogen-only implant, a levonorgestrel intrauterine system, the progestogen-only pill, the copper IUD or condoms.\nSupport: smoking cessation referral, safer sex advice, and review of the chosen method.',
    rubric: 'Risk assessment 3 marks. Correct UKMEC reasoning 3 marks. Suitable alternatives 3 marks. Cessation support and follow-up 1 mark.',
    difficulty: 'hard', bloom: 'Apply', marks: 10, used: 1,
  ),
  SeedQ(
    module: 'CONTRA', topic: 'Sterilisation', type: 'mcq',
    text: 'Which statement about female sterilisation is correct?',
    options: ['It is immediately effective', 'It is more effective than a levonorgestrel intrauterine system', 'It should be regarded as irreversible and regret is more common in young women', 'It protects against sexually transmitted infection', 'It requires no counselling'],
    correct: 2, difficulty: 'medium', bloom: 'Understand', marks: 1,
    explanation: 'Sterilisation is permanent, has a small failure rate, does not protect against infection, and regret is commoner at younger ages and after coercion.',
  ),
];

const seedExams = <Map<String, dynamic>>[
  {
    'title': 'CMS 241 Final Examination',
    'code': 'CMS241-FINAL-A',
    'duration': 120,
    'form': 'A',
    'status': 'published',
    'modules': ['ANC', 'L&D', 'GYN-ONC'],
  },
  {
    'title': 'Mid-course quiz - Antenatal care',
    'code': 'CMS241-QUIZ-1',
    'duration': 30,
    'form': 'A',
    'status': 'draft',
    'modules': ['ANC'],
  },
];

Future<void> seedDatabase(Backend db) async {
  final now = DateTime.now().toIso8601String();
  final moduleIds = <String, int>{};
  final topicIds = <String, int>{};

  for (var i = 0; i < seedModules.length; i++) {
    final m = seedModules[i];
    final id = await db.insert('modules', {
      'code': m.code,
      'name': m.name,
      'description': m.description,
      'color': m.color,
      'position': i,
      'created_at': now,
    });
    moduleIds[m.code] = id;
    for (var j = 0; j < m.topics.length; j++) {
      final tid = await db.insert('topics', {'module_id': id, 'name': m.topics[j], 'position': j});
      topicIds['${m.code}|${m.topics[j]}'] = tid;
    }
  }

  var counter = 0;
  for (final q in seedQuestions) {
    counter++;
    final moduleId = moduleIds[q.module];
    final topicId = topicIds['${q.module}|${q.topic}'];
    final qid = await db.insert('questions', {
      'module_id': moduleId,
      'topic_id': topicId,
      'type': q.type,
      'code': 'Q-${q.module}-${counter.toString().padLeft(3, '0')}',
      'text': q.text,
      'text_ar': q.textAr,
      'explanation': q.explanation,
      'difficulty': q.difficulty,
      'bloom': q.bloom,
      'marks': q.marks,
      'used_count': q.used,
      'status': 'published',
      'tags': counter % 3 == 0
          ? 'high-yield'
          : (counter % 3 == 1 ? 'revision' : 'high-yield, revision'),
      'case_text': q.caseText,
      'model_answer': q.modelAnswer,
      'rubric': q.rubric,
      'created_at': now,
      'updated_at': now,
    });
    final options = q.options ?? const <String>[];
    for (var i = 0; i < options.length; i++) {
      await db.insert('question_options', {
        'question_id': qid,
        'label': String.fromCharCode(65 + i),
        'text': options[i],
        'is_correct': (q.correct == i) ? 1 : 0,
        'position': i,
      });
    }
    final subparts = q.subparts ?? const <String>[];
    for (var i = 0; i < subparts.length; i++) {
      await db.insert('question_subparts', {
        'question_id': qid,
        'prompt': subparts[i],
        'marks': 1,
        'position': i,
      });
    }
  }

  for (final e in seedExams) {
    final mods = (e['modules'] as List).cast<String>();
    final rows = await db.select('questions',
        where: 'module_id IN (${List.filled(mods.length, '?').join(',')})',
        whereArgs: mods.map((m) => moduleIds[m]).toList(),
        limit: 12);
    final examId = await db.insert('exams', {
      'title': e['title'],
      'code': e['code'],
      'duration_min': e['duration'],
      'total_marks': rows.length.toDouble(),
      'form': e['form'],
      'status': e['status'],
      'created_at': now,
    });
    var pos = 0;
    for (final r in rows) {
      await db.insert('exam_questions', {
        'exam_id': examId,
        'question_id': r['id'],
        'position': pos++,
        'marks': r['marks'],
      });
    }
  }

  // A few text materials so the Materials screen is not empty.
  final materials = <List<String>>[
    ['ANC', 'Booking visit', 'Booking visit checklist', 'booking-checklist.txt'],
    ['ANC', 'Hypertensive disorders', 'Management of severe pre-eclampsia', 'severe-preeclampsia.txt'],
    ['L&D', 'Postpartum haemorrhage', 'PPH drill - step by step', 'pph-drill.txt'],
    ['GYN-ONC', 'Endometrial cancer', 'Postmenopausal bleeding pathway', 'pmb-pathway.txt'],
  ];
  for (final m in materials) {
    final body = 'MedQ sample note\n\n${m[2]}\n\nReplace this file with your own lecture notes, slides or images.\n';
    await db.insert('materials', {
      'module_id': moduleIds[m[0]],
      'topic_id': topicIds['${m[0]}|${m[1]}'],
      'title': m[2],
      'filename': m[3],
      'mime_type': 'text/plain',
      'size_bytes': body.length,
      'data': Uint8List.fromList(utf8.encode(body)),
      'created_at': now,
    });
  }
}
