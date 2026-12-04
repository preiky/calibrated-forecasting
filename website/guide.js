document.querySelectorAll('.highlight pre').forEach(pre=>{
  const button=document.createElement('button'); button.className='copy';button.textContent='Copy';
  button.addEventListener('click',async()=>{
    try { await navigator.clipboard.writeText(pre.textContent); }
    catch {
      const field=document.createElement('textarea');field.value=pre.textContent;
      field.style.position='fixed';field.style.opacity='0';document.body.append(field);field.select();
      let ok=false;try{ok=document.execCommand('copy');}catch{}field.remove();
      if(!ok){const range=document.createRange();range.selectNodeContents(pre);const selection=getSelection();selection.removeAllRanges();selection.addRange(range);button.textContent='Press Ctrl+C';return;}
    }
    button.textContent='Copied';setTimeout(()=>button.textContent='Copy',1400);
  });pre.parentElement.prepend(button);
});