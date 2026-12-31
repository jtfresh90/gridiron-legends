async()=>{const t=__g.EXT.find(t=>t.abbr==='BUF'),a=__g.EXT.find(t=>t.abbr==='MIA');
 const x=[...document.querySelectorAll('[data-a]')].find(e=>/exhibition|play now/i.test(e.textContent));x&&x.click();await new Promise(r=>setTimeout(r,3000));
 const c=document.createElement('canvas');c.width=1024;c.height=2048;const base=Object.assign({},t.field),out={info:{base}};
 __g.Art.field(c,t,__g.E.RULES.pro,{away:a});await new Promise(r=>setTimeout(r,4000));
 const V2=[['grass','stripes'],['grass','checker'],['grass','plain'],['turf','stripes'],['turf','checker'],['turf','plain'],['concrete','plain'],['dirt','plain'],['snow','stripes']];
 for(const [s,p] of V2)for(const mid of [1,0]){t.field=Object.assign({},base,{surf:s==='snow'?'grass':s,pat:p,mid});__g.Art.field(c,t,__g.E.RULES.pro,{away:a,snow:s==='snow'});out['field_'+s+'_'+p+'_'+mid+'.png']=c.toDataURL().split(',')[1];}
 t.field=base;return out;}
