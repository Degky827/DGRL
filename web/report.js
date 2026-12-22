'use strict';

function showTranscript(report, bytes, preview) {
  const blob = new Blob([bytes], {type: 'application/pdf'});
  const url = URL.createObjectURL(blob);
  const dialog = document.createElement('dialog');
  dialog.id = 'transcript';
  dialog.setAttribute('aria-label', 'Transcript preview');
  const add = (parent, tag, value) => {
    const node = document.createElement(tag);
    if (value != null) node.textContent = value;
    parent.append(node);
    return node;
  };
  add(dialog, 'style', `
    #transcript {width:min(880px,92vw);max-height:90vh;box-sizing:border-box;
      padding:0;border:none;border-radius:12px;color:#152843;background:white;
      font:14px/1.5 system-ui;overflow:auto}
    #transcript::backdrop {background:#091a35aa}
    #transcript nav {position:sticky;top:0;background:#eff5ff;display:flex;
      flex-wrap:wrap;gap:8px;padding:12px;align-items:center}
    #transcript button,#transcript a {font:inherit;color:white;background:#124fb6;
      border:0;border-radius:8px;padding:8px 14px;text-decoration:none;cursor:pointer}
    #transcript button:last-child {margin-left:auto;background:#344964}
    #transcript article {padding:20px;overflow-wrap:anywhere}
    #transcript h1,#transcript h2 {color:#124fb6;line-height:1.2;break-after:avoid}
    #transcript h1 {font-size:22px}
    #transcript h2 {font-size:16px;margin-top:24px}
    #transcript table {border-collapse:collapse;width:100%;font-size:12px}
    #transcript th,#transcript td {text-align:left;padding:6px;border-bottom:1px solid #cedbec}
    #transcript tr {break-inside:avoid}
    @media print {
      body > :not(#transcript) {display:none!important}
      html,body,#transcript {display:block!important;position:static!important;
        width:100%!important;height:auto!important;max-height:none!important;
        overflow:visible!important;margin:0!important;transform:none!important}
      #transcript nav,#transcript::backdrop {display:none!important}
      #transcript article {padding:0}
    }
  `);
  const actions = add(dialog,'nav');
  const save = add(actions,'a','Download PDF');
  save.href = url;
  save.download = 'DGRL-transcript.pdf';
  add(actions,'button','Print / Save as PDF').onclick = () => window.print();
  add(actions,'button','Close').onclick = () => dialog.close();
  const page = add(dialog,'article');
  add(page,'h1','Digital Grade-Report Locker');
  add(page,'strong','Official Academic Transcript');
  add(page,'p',report.student);
  add(page,'p','CGPA: ' + report.cgpa + ' · ' + new Date().toLocaleDateString());
  for (const term of report.terms) {
    add(page,'h2',term.name + ' · GPA: ' + term.gpa);
    const table = add(page,'table');
    const header = add(add(table,'thead'),'tr');
    for (const name of ['Code','Course','Cr','Mid','Assign.','Final','Total','Grade'])
      add(header,'th',name);
    const body = add(table,'tbody');
    for (const row of term.rows) {
      const line = add(body,'tr');
      for (const value of row) add(line,'td',value);
    }
  }
  dialog.onclose = () => {
    dialog.remove();
    setTimeout(() => URL.revokeObjectURL(url), 30000);
  };
  document.body.append(dialog);
  dialog.showModal();
  if (!preview) save.click();
}
