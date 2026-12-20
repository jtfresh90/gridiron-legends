async()=>{const T=THREE;const log=[];
/* ===== Model C import v3: the whole pack at once, fitted to the mannequin's own pose =====
   1. The pack is static and its mannequin stands in its own pose (wider stance, different arm angle) from the game's
      animation rig. We pose the game skeleton onto the mannequin (per-bone ICP against the naked old skin), so the rig
      lies exactly inside the mannequin.
   2. Mannequin parts take skin weights from that fitted rig + old skin; every garment takes weights from the mannequin
      surface it covers (never from other meshes), so body and clothes deform together.
   3. Everything is then un-posed (inverse linear-blend skinning) into the rig's rest pose in one go, bound to the
      unchanged rig, so all animation clips keep working.  The helmets use the same Head-bone un-pose (matrix stored). */
const g=await new Promise((r,j)=>new T.GLTFLoader().load('file:///tmp/fv/player.glb',r,undefined,j));const pl=g.scene;pl.updateMatrixWorld(true);
let ref=null;const src=[];pl.traverse(m=>{if(m.isSkinnedMesh){if(!ref)ref=m;src.push(m);}});
const BN=ref.skeleton.bones,NB=BN.length,nm0=b=>b.name.replace(/^mixamorig:?/,''),bidx=new Map(BN.map((b,i)=>[b,i]));
const PAR=BN.map(b=>bidx.has(b.parent)?bidx.get(b.parent):-1);
BN.forEach(b=>b.updateWorldMatrix(true,false));
const REST=BN.map(b=>b.matrixWorld.clone()),RESTI=REST.map(m=>m.clone().invert()),REST_Q=BN.map(b=>b.quaternion.clone()),REST_P=BN.map(b=>b.position.clone());
const S=0.006351145067397072,mfoot=window.__MFOOT;
const plBox=new T.Box3();for(const m of src){if(/Eyes/.test(m.name))continue;plBox.expandByObject(m);}
const pfoot=[(plBox.min.x+plBox.max.x)/2,plBox.min.y,(plBox.min.z+plBox.max.z)/2];
const Amat=new T.Matrix4().makeTranslation(pfoot[0],pfoot[1],pfoot[2]).multiply(new T.Matrix4().makeScale(S,S,S)).multiply(new T.Matrix4().makeTranslation(-mfoot[0],-mfoot[1],-mfoot[2]));
/* ---- load the pack ---- */
const items=JSON.parse(window.__ITEMS),L=[];
for(const it of items){const url='file:///tmp/fv/m/'+it.f;let o;if(it.f.endsWith('.fbx'))o=await new Promise((r,j)=>new T.FBXLoader().load(url,r,undefined,j));else o=await new Promise((r,j)=>new T.OBJLoader().load(url,r,undefined,j));
 let mm=null;o.traverse(m=>{if(m.isMesh&&!mm)mm=m;});o.updateMatrixWorld(true);
 const geo=mm.geometry.clone();geo.applyMatrix4(mm.matrixWorld);
 for(const a of Object.keys(geo.attributes)){if(!['position','normal','uv'].includes(a))geo.deleteAttribute(a);}
 if(!geo.attributes.normal)geo.computeVertexNormals();geo.groups=[];
 geo.applyMatrix4(Amat);L.push({it,geo,man:/^m_/.test(it.n)});}
/* ---- spatial grid helper ---- */
const CS=2.5;
function Grid(P,N){this.P=P;this.N=N;this.g=new Map();const n=P.length/3;for(let i=0;i<n;i++){const k=this.key(P[i*3],P[i*3+1],P[i*3+2]);let a=this.g.get(k);if(!a){a=[];this.g.set(k,a);}a.push(i);}}
Grid.prototype.key=function(x,y,z){return (Math.floor(x/CS)+400)+','+(Math.floor(y/CS)+400)+','+(Math.floor(z/CS)+400);};
/* k nearest (normal-aware when nx given) within rmax */
Grid.prototype.knn=function(x,y,z,nx,ny,nz,k,rmax,ndot){const cx=Math.floor(x/CS),cy=Math.floor(y/CS),cz=Math.floor(z/CS),R=Math.ceil(rmax/CS);let best=[];const P=this.P,N=this.N,use=nx!==undefined&&N&&ndot!==undefined;
 for(let r=0;r<=R;r++){for(let dx=-r;dx<=r;dx++)for(let dy=-r;dy<=r;dy++){const face=Math.abs(dx)===r||Math.abs(dy)===r;for(let dz=-r;dz<=r;dz+=(face||r===0?1:2*r)){const a=this.g.get((cx+dx+400)+','+(cy+dy+400)+','+(cz+dz+400));if(!a)continue;for(const i of a){const d=(P[i*3]-x)**2+(P[i*3+1]-y)**2+(P[i*3+2]-z)**2;if(d>rmax*rmax)continue;if(use&&N[i*3]*nx+N[i*3+1]*ny+N[i*3+2]*nz<ndot)continue;best.push([d,i]);}}}
  if(best.length>=k){best.sort((a,b)=>a[0]-b[0]);if(Math.sqrt(best[k-1][0])<=r*CS)break;}}
 best.sort((a,b)=>a[0]-b[0]);return best.slice(0,k);};
/* ---- fit targets: naked mannequin (body/head/legs/upper legs) and shoes ---- */
function cat(names){const P=[],N=[];for(const x of L){if(!names.includes(x.it.n))continue;const pa=x.geo.attributes.position,na=x.geo.attributes.normal;for(let i=0;i<pa.count;i++){P.push(pa.getX(i),pa.getY(i),pa.getZ(i));N.push(na.getX(i),na.getY(i),na.getZ(i));}}return new Grid(P,N);}
const TB=cat(['m_body','m_head','m_legs','m_upper']),TS=cat(['m_shoes']),TG=cat(['pants_default','jersey_default']);const GB=/^(Hips|LeftUpLeg|RightUpLeg|Spine|Spine1)$/;/* the hips, thighs and lower torso are hidden under the old pants/shirt, so those bones are fitted garment-to-garment */
/* ---- source: the old naked skin in rest pose, tagged by dominant bone ---- */
const SV=[],SVN=[];const SRCB=[];/* per bone: {p:[x,y,z...],n:[...],tgt:Grid} */
for(let j=0;j<NB;j++)SRCB.push({p:[],n:[],shoe:false});
for(const m of src){if(!/^Mesh006|^covers$|^shoes$|^Mesh004$|^Mesh004_1$|^shirt$/.test(m.name))continue;const shoe=m.name==='shoes',garm=/^Mesh004|^shirt$/.test(m.name);const pa=m.geometry.attributes.position,na=m.geometry.attributes.normal,si=m.geometry.attributes.skinIndex,sw=m.geometry.attributes.skinWeight;const map=m.skeleton.bones.map(b=>bidx.get(b));const v=new T.Vector3(),n3=new T.Matrix3().getNormalMatrix(m.matrixWorld),nv=new T.Vector3();
 for(let i=0;i<pa.count;i+=(shoe?9:garm?6:3)){let bj=-1,bw=0;for(let q=0;q<4;q++){const w=[sw.getX(i),sw.getY(i),sw.getZ(i),sw.getW(i)][q];if(w>bw){bw=w;bj=map[[si.getX(i),si.getY(i),si.getZ(i),si.getW(i)][q]];}}if(bj<0||bw<.5)continue;
  const nmB=nm0(BN[bj]),isFoot=/Foot|Toe/.test(nmB);if(garm!==GB.test(nmB))continue;if(!garm&&shoe!==isFoot)continue;if(garm&&isFoot)continue;
  v.fromBufferAttribute(pa,i).applyMatrix4(m.matrixWorld);nv.fromBufferAttribute(na,i).applyMatrix3(n3).normalize();const S_=SRCB[bj];S_.p.push(v.x,v.y,v.z);S_.n.push(nv.x,nv.y,nv.z);S_.shoe=shoe;S_.garm=garm;}}
log.push('bones with source verts: '+SRCB.map((s,j)=>nm0(BN[j])+':'+s.p.length/3).join(' '));
/* ---- Horn's quaternion method for the best rotation a->b about the origin ---- */
function hornQ(Sxx,Sxy,Sxz,Syx,Syy,Syz,Szx,Szy,Szz){const N=[[Sxx+Syy+Szz,Syz-Szy,Szx-Sxz,Sxy-Syx],[Syz-Szy,Sxx-Syy-Szz,Sxy+Syx,Szx+Sxz],[Szx-Sxz,Sxy+Syx,-Sxx+Syy-Szz,Syz+Szy],[Sxy-Syx,Szx+Sxz,Syz+Szy,-Sxx-Syy+Szz]];
 /* Jacobi eigen-decomposition of the symmetric 4x4 */
 const A=N.map(r=>r.slice()),V=[[1,0,0,0],[0,1,0,0],[0,0,1,0],[0,0,0,1]];
 for(let sweep=0;sweep<30;sweep++){let off=0;for(let i=0;i<4;i++)for(let j=i+1;j<4;j++)off+=A[i][j]*A[i][j];if(off<1e-18)break;
  for(let p=0;p<3;p++)for(let q=p+1;q<4;q++){if(Math.abs(A[p][q])<1e-20)continue;const th=(A[q][q]-A[p][p])/(2*A[p][q]),t=Math.sign(th||1)/(Math.abs(th)+Math.sqrt(th*th+1)),c=1/Math.sqrt(t*t+1),s=t*c;
   for(let k=0;k<4;k++){const akp=A[k][p],akq=A[k][q];A[k][p]=c*akp-s*akq;A[k][q]=s*akp+c*akq;}
   for(let k=0;k<4;k++){const apk=A[p][k],aqk=A[q][k];A[p][k]=c*apk-s*aqk;A[q][k]=s*apk+c*aqk;}
   for(let k=0;k<4;k++){const vkp=V[k][p],vkq=V[k][q];V[k][p]=c*vkp-s*vkq;V[k][q]=s*vkp+c*vkq;}}}
 let bi=0;for(let i=1;i<4;i++)if(A[i][i]>A[bi][bi])bi=i;return new T.Quaternion(V[1][bi],V[2][bi],V[3][bi],V[0][bi]).normalize();}
/* ---- fit the rig to the mannequin ---- */
function fk(){for(const b of BN)b.updateWorldMatrix(false,false);/* parents come first in bone order? make sure: */ }
const order=[];{const seen=new Set();const visit=j=>{if(seen.has(j))return;if(PAR[j]>=0)visit(PAR[j]);seen.add(j);order.push(j);};for(let j=0;j<NB;j++)visit(j);}
function updateAll(){for(const j of order)BN[j].updateWorldMatrix(false,false);}
updateAll();
const tmpM=new T.Matrix4(),pv=new T.Vector3(),q1=new T.Quaternion(),q2=new T.Quaternion(),q3=new T.Quaternion();
function fitBone(j,rmax,ndot,allowT){const s=SRCB[j];const n=s.p.length/3;if(n<25)return 0;const tg=s.garm?TG:s.shoe?TS:TB;
 tmpM.multiplyMatrices(BN[j].matrixWorld,RESTI[j]);const e=tmpM.elements;const J=new T.Vector3().setFromMatrixPosition(BN[j].matrixWorld);
 let sxx=0,sxy=0,sxz=0,syx=0,syy=0,syz=0,szx=0,szy=0,szz=0,cnt=0,res=0,tx=0,ty=0,tz=0;
 for(let i=0;i<n;i++){const x=s.p[i*3],y=s.p[i*3+1],z=s.p[i*3+2];const px=e[0]*x+e[4]*y+e[8]*z+e[12],py=e[1]*x+e[5]*y+e[9]*z+e[13],pz=e[2]*x+e[6]*y+e[10]*z+e[14];
  const nx0=s.n[i*3],ny0=s.n[i*3+1],nz0=s.n[i*3+2];const nx=e[0]*nx0+e[4]*ny0+e[8]*nz0,ny=e[1]*nx0+e[5]*ny0+e[9]*nz0,nz=e[2]*nx0+e[6]*ny0+e[10]*nz0;const nl=Math.hypot(nx,ny,nz)||1;
  const h=tg.knn(px,py,pz,nx/nl,ny/nl,nz/nl,1,rmax,ndot);if(!h.length)continue;const t=h[0][1];const ax=px-J.x,ay=py-J.y,az=pz-J.z,bx=tg.P[t*3]-J.x,by=tg.P[t*3+1]-J.y,bz=tg.P[t*3+2]-J.z;
  sxx+=ax*bx;sxy+=ax*by;sxz+=ax*bz;syx+=ay*bx;syy+=ay*by;syz+=ay*bz;szx+=az*bx;szy+=az*by;szz+=az*bz;cnt++;res+=Math.sqrt(h[0][0]);tx+=tg.P[t*3]-px;ty+=tg.P[t*3+1]-py;tz+=tg.P[t*3+2]-pz;}
 if(cnt<n*.25)return 0;
 const dq=hornQ(sxx,sxy,sxz,syx,syy,syz,szx,szy,szz);/* world-space rotation about J */
 let ang=2*Math.acos(Math.min(1,Math.abs(dq.w)));if(ang>.3){const k=.3/ang;if(dq.w<0)dq.set(-dq.x,-dq.y,-dq.z,-dq.w);dq.slerp(new T.Quaternion(),1-k);}
 const par=BN[j].parent;par.getWorldQuaternion(q1);q2.copy(q1).invert().multiply(dq).multiply(q1);BN[j].quaternion.premultiply(q2).normalize();
 if(allowT&&j===0){BN[j].position.x+=tx/cnt*.5;BN[j].position.y+=ty/cnt*.5;BN[j].position.z+=tz/cnt*.5;}
 updateAll();return res/cnt;}
const FITORD=order.filter(j=>SRCB[j].p.length>=75&&!/Index|Thumb|Toe/.test(nm0(BN[j])));/* fingers and toes follow their hand/foot: fitting them alone drifts */
for(let it=0;it<32;it++){const rmax=it<8?18:it<16?9:5,ndot=it<8?-.2:.3;let tot=0,c=0;for(const j of FITORD){const r=fitBone(j,rmax,ndot,it<24);if(r){tot+=r;c++;}}if(it%10===9||it===0)log.push('fit iter '+it+' mean resid '+(tot/c).toFixed(3));}
/* ---- report per-bone residual after the fit ---- */
{const rep=[];for(const j of FITORD){tmpM.multiplyMatrices(BN[j].matrixWorld,RESTI[j]);const e=tmpM.elements,s=SRCB[j],tg=s.garm?TG:s.shoe?TS:TB;let r=0,c=0,mx=0;for(let i=0;i<s.p.length/3;i+=2){const x=s.p[i*3],y=s.p[i*3+1],z=s.p[i*3+2];const px=e[0]*x+e[4]*y+e[8]*z+e[12],py=e[1]*x+e[5]*y+e[9]*z+e[13],pz=e[2]*x+e[6]*y+e[10]*z+e[14];const h=tg.knn(px,py,pz,undefined,undefined,undefined,1,20);if(h.length){const d=Math.sqrt(h[0][0]);r+=d;c++;mx=Math.max(mx,d);}}rep.push(nm0(BN[j])+' '+(r/c).toFixed(2)+'/'+mx.toFixed(1));}log.push('resid mean/max per bone: '+rep.join(' | '));}
/* skinning matrices of the fitted pose: v_rest -> v_native */
const MB=BN.map((b,j)=>b.matrixWorld.clone().multiply(RESTI[j]));
const wpos=BN.map(b=>new T.Vector3().setFromMatrixPosition(b.matrixWorld));
/* fitted pose, for the record */
log.push('rotation from rest (deg): '+FITORD.map(j=>{const q=BN[j].quaternion.clone().multiply(REST_Q[j].clone().invert());return nm0(BN[j])+' '+(2*Math.acos(Math.min(1,Math.abs(q.w)))*57.3).toFixed(0);}).join(', '));
log.push('fitted joints: '+['Hips','LeftUpLeg','LeftLeg','LeftFoot','LeftArm','LeftForeArm','LeftHand','RightUpLeg','RightArm','Head'].map(n=>{const j=BN.findIndex(b=>nm0(b)===n);return n+'('+wpos[j].toArray().map(x=>x.toFixed(1))+')';}).join(' '));
/* ---- weights ---- */
const OLDP=[],OLDN=[],OLDI=[],OLDW=[];
for(const m of src){if(!/^Mesh006|^covers$|^shoes$/.test(m.name))continue;const pa=m.geometry.attributes.position,na=m.geometry.attributes.normal,si=m.geometry.attributes.skinIndex,sw=m.geometry.attributes.skinWeight;const map=m.skeleton.bones.map(b=>bidx.get(b));const v=new T.Vector3(),nv=new T.Vector3(),n3=new T.Matrix3().getNormalMatrix(m.matrixWorld);
 for(let i=0;i<pa.count;i++){const ii=[si.getX(i),si.getY(i),si.getZ(i),si.getW(i)].map(q=>map[q]),ww=[sw.getX(i),sw.getY(i),sw.getZ(i),sw.getW(i)];v.fromBufferAttribute(pa,i).applyMatrix4(m.matrixWorld);nv.fromBufferAttribute(na,i).applyMatrix3(n3).normalize();
  /* pose it with its own weights (fitted pose) */
  let X=0,Y=0,Z=0,NX=0,NY=0,NZ=0;for(let q=0;q<4;q++){if(!(ww[q]>0)||ii[q]<0)continue;const e=MB[ii[q]].elements;X+=ww[q]*(e[0]*v.x+e[4]*v.y+e[8]*v.z+e[12]);Y+=ww[q]*(e[1]*v.x+e[5]*v.y+e[9]*v.z+e[13]);Z+=ww[q]*(e[2]*v.x+e[6]*v.y+e[10]*v.z+e[14]);NX+=ww[q]*(e[0]*nv.x+e[4]*nv.y+e[8]*nv.z);NY+=ww[q]*(e[1]*nv.x+e[5]*nv.y+e[9]*nv.z);NZ+=ww[q]*(e[2]*nv.x+e[6]*nv.y+e[10]*nv.z);}
  const nl=Math.hypot(NX,NY,NZ)||1;OLDP.push(X,Y,Z);OLDN.push(NX/nl,NY/nl,NZ/nl);for(let q=0;q<4;q++){OLDI.push(ii[q]<0?0:ii[q]);OLDW.push(ii[q]<0?0:ww[q]);}}}
const GOLD=new Grid(OLDP,OLDN);log.push('old skin posed verts '+OLDP.length/3);
function blendW(grid,SI,SW,x,y,z,nx,ny,nz,K,rmax,ndot){const h=grid.knn(x,y,z,nx,ny,nz,K,rmax,ndot);const acc={};let used=h;if(!h.length)return null;for(const [d,i] of h){const w0=1/(Math.sqrt(d)+.3);for(let q=0;q<4;q++){const j=SI[i*4+q],w=SW[i*4+q]*w0;if(w>0)acc[j]=(acc[j]||0)+w;}}return acc;}
/* welded weight smoothing across a set of geometries */
function smooth(geos,accs,iters,a){const H=new Map();const ids=[];let nid=0;const wk=(x,y,z)=>Math.round(x*40)+','+Math.round(y*40)+','+Math.round(z*40);
 geos.forEach(g=>{const pa=g.attributes.position,m=[];for(let i=0;i<pa.count;i++){const k=wk(pa.getX(i),pa.getY(i),pa.getZ(i));let id=H.get(k);if(id===undefined){id=nid++;H.set(k,id);}m.push(id);}ids.push(m);});
 let W=new Array(nid);const nb=Array.from({length:nid},()=>new Set());
 geos.forEach((g,gi)=>{const ix=g.index?g.index.array:null,n=ix?ix.length:g.attributes.position.count;for(let t=0;t<n;t+=3){const v=[0,1,2].map(q=>ids[gi][ix?ix[t+q]:t+q]);for(let q=0;q<3;q++){nb[v[q]].add(v[(q+1)%3]);nb[v[q]].add(v[(q+2)%3]);}}
  accs[gi].forEach((acc,i)=>{const id=ids[gi][i];if(!W[id]&&acc){let tot=0;for(const k in acc)tot+=acc[k];const o={};for(const k in acc)o[k]=acc[k]/tot;W[id]=o;}});});
 for(let it=0;it<iters;it++){const N=new Array(nid);for(let v=0;v<nid;v++){if(!W[v])continue;const o={};for(const k in W[v])o[k]=W[v][k]*(1-a);const ns=[...nb[v]].filter(u=>W[u]);if(ns.length){for(const u of ns)for(const k in W[u])o[k]=(o[k]||0)+W[u][k]*a/ns.length;}N[v]=o;}W=N;}
 geos.forEach((g,gi)=>{const n=g.attributes.position.count,si=new Uint16Array(n*4),sw=new Float32Array(n*4);for(let i=0;i<n;i++){const w=W[ids[gi][i]]||{0:1};const e=Object.entries(w).sort((p,q)=>q[1]-p[1]).slice(0,4);let s=0;for(const [,x] of e)s+=x;e.forEach(([j,x],q)=>{si[i*4+q]=+j;sw[i*4+q]=x/s;});}g.setAttribute('skinIndex',new T.Uint16BufferAttribute(si,4));g.setAttribute('skinWeight',new T.Float32BufferAttribute(sw,4));});}
/* analytic trunk/pelvis/leg weights on the fitted rig (the old skin has nothing under the old pants/shirt, so it cannot weight these) */
const J=n=>BN.findIndex(b=>nm0(b)===n),jp=n=>wpos[J(n)];
const sm=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x-a)/(b-a)));return t*t*(3-2*t);};
const yH=jp('Hips').y,yS0=jp('Spine').y,yS1=jp('Spine1').y,yS2=jp('Spine2').y,xC=(jp('LeftUpLeg').x+jp('RightUpLeg').x)/2,yHip=(jp('LeftUpLeg').y+jp('RightUpLeg').y)/2;
const LEG={L:[jp('LeftUpLeg'),jp('LeftLeg'),jp('LeftFoot'),J('LeftUpLeg'),J('LeftLeg'),J('LeftFoot')],R:[jp('RightUpLeg'),jp('RightLeg'),jp('RightFoot'),J('RightUpLeg'),J('RightLeg'),J('RightFoot')]};
const sideOf=x=>x>xC?'L':'R';
function add(acc,j,w){if(w>1e-4)acc[j]=(acc[j]||0)+w;}
function legChain(acc,side,p,f){const [h,k,a,ih,ik,ia]=LEG[side];/* position along the leg: project on hip-knee and knee-ankle */const along=(A,B)=>{const ab=B.clone().sub(A),t=p.clone().sub(A).dot(ab)/ab.lengthSq();return t;};
 const t1=along(h,k),t2=along(k,a);/* knee blend +-6cm, ankle blend +-4cm */const len1=h.distanceTo(k),len2=k.distanceTo(a);
 const sK=sm(-6,6,(t1-1)*len1)*(t1<1.5?1:0)+(t1>=1.5?1:0),wFoot=sm(-4,4,(t2-1)*len2);
 const wUp=(1-sK),wLeg=sK*(1-wFoot),wFt=sK*wFoot;add(acc,ih,f*wUp);add(acc,ik,f*wLeg);add(acc,ia,f*wFt);}
function analyticW(x,y,z){const p=new T.Vector3(x,y,z),acc={};
 /* pelvis -> leg fraction, crotch split left/right with a soft centre line */
 const f=sm(yHip-10,yHip+1,yHip-y)*0+ (1-sm(yHip-8,yHip+4,y));/* 1 below the hip joints, 0 above the waist */
 const sL=sm(-2.5,2.5,x-xC),sR=1-sL;
 if(f>0){legChain(acc,'L',p,f*sL);legChain(acc,'R',p,f*sR);}
 /* trunk chain by height: Hips -> Spine -> Spine1 -> Spine2 */
 const tr=1-f;if(tr>0){const a0=1-sm(yH,yS0,y),a1=sm(yH,yS0,y)*(1-sm(yS0,yS1,y)),a2=sm(yS0,yS1,y)*(1-sm(yS1,yS2,y)),a3=sm(yS1,yS2,y);add(acc,J('Hips'),tr*a0);add(acc,J('Spine'),tr*a1);add(acc,J('Spine1'),tr*a2);add(acc,J('Spine2'),tr*a3);}
 return acc;}
const armish=j=>/Arm|Hand|Shoulder|Head|Neck|Index|Thumb/.test(nm0(BN[j]));
/* 1) mannequin parts: from the old skin posed onto the mannequin */
const MA=L.filter(x=>x.man);
{const accs=MA.map(x=>{const pa=x.geo.attributes.position,na=x.geo.attributes.normal,r=[];for(let i=0;i<pa.count;i++){const x_=pa.getX(i),y_=pa.getY(i),z_=pa.getZ(i);let w=blendW(GOLD,OLDI,OLDW,x_,y_,z_,na.getX(i),na.getY(i),na.getZ(i),4,60,-.3);
   const nmP=x.it.n;let dom=-1,bw=0;if(w)for(const k in w)if(w[k]>bw){bw=w[k];dom=+k;}
   const isLeg=nmP==='m_legs'||nmP==='m_upper';if(nmP!=='m_head'&&nmP!=='m_shoes'&&(isLeg&&y_>jp('LeftFoot').y+3||nmP==='m_body'&&y_<yS2&&!(dom>=0&&armish(dom))))w=analyticW(x_,y_,z_);r.push(w);}return r;});smooth(MA.map(x=>x.geo),accs,2,.5);}
/* 2) the mannequin is the weight source for everything worn */
const MP=[],MN=[],MI=[],MW=[];for(const x of MA){if(x.it.n==='m_shoes'||x.it.n==='m_head'&&false)continue;const pa=x.geo.attributes.position,na=x.geo.attributes.normal,si=x.geo.attributes.skinIndex,sw=x.geo.attributes.skinWeight;for(let i=0;i<pa.count;i++){MP.push(pa.getX(i),pa.getY(i),pa.getZ(i));MN.push(na.getX(i),na.getY(i),na.getZ(i));for(let q=0;q<4;q++){MI.push(si.getX(i)===undefined?0:[si.getX(i),si.getY(i),si.getZ(i),si.getW(i)][q]);MW.push([sw.getX(i),sw.getY(i),sw.getZ(i),sw.getW(i)][q]);}}}
/* a garment follows only the part of the mannequin it covers: pants/socks never the arms or hands resting beside them, jerseys never the hands */
const subG=pred=>{const P=[],N=[],I=[],W=[];const n=MP.length/3;for(let i=0;i<n;i++){let bj=0,bw=-1;for(let q=0;q<4;q++)if(MW[i*4+q]>bw){bw=MW[i*4+q];bj=MI[i*4+q];}if(!pred(nm0(BN[bj])))continue;P.push(MP[i*3],MP[i*3+1],MP[i*3+2]);N.push(MN[i*3],MN[i*3+1],MN[i*3+2]);for(let q=0;q<4;q++){I.push(MI[i*4+q]);W.push(MW[i*4+q]);}}return {g:new Grid(P,N),I,W};};
const SRC_P=subG(n=>!/Arm|Hand|Shoulder|Index|Thumb/.test(n)),SRC_T=subG(n=>!/Arm|Hand|Index|Thumb/.test(n)||/Shoulder/.test(n)),SRC_A=subG(n=>/Arm/.test(n)&&!/Shoulder|Hand/.test(n)),SRC_J=subG(n=>!/Hand|Index|Thumb/.test(n));
log.push('garment sources: pants '+SRC_P.I.length/4+' torso '+SRC_T.I.length/4+' arm '+SRC_A.I.length/4);
const wf=(S,x,y,z,nx,ny,nz)=>blendW(S.g,S.I,S.W,x,y,z,nx,ny,nz,6,30,-.1)||blendW(S.g,S.I,S.W,x,y,z,undefined,undefined,undefined,6,200);
const near=(S,x,y,z)=>{const h=S.g.knn(x,y,z,undefined,undefined,undefined,1,60);return h.length?h[0][0]:1e9;};
for(const x of L){if(x.man)continue;const pa=x.geo.attributes.position,na=x.geo.attributes.normal,r=[],jer=/^(jersey|shirt)/.test(x.it.n);
 for(let i=0;i<pa.count;i++){const X=pa.getX(i),Y=pa.getY(i),Z=pa.getZ(i),NX=na.getX(i),NY=na.getY(i),NZ=na.getZ(i);
  if(jer){const dT=near(SRC_T,X,Y,Z),dA=near(SRC_A,X,Y,Z);r.push(dA<dT*.6?wf(SRC_J,X,Y,Z,NX,NY,NZ):wf(SRC_T,X,Y,Z,NX,NY,NZ));}
  else r.push(wf(SRC_P,X,Y,Z,NX,NY,NZ));}
 smooth([x.geo],[r],3,.5);}
/* ---- NO un-posing: the pack stays exactly as modelled (its own pose and proportions); the rig is what moved ---- */
const inv=new T.Matrix4().copy(ref.matrixWorld).invert();
const outMeshes=[];
for(const x of L){const geo=x.geo,pa=geo.attributes.position,na=geo.attributes.normal;const v=new T.Vector3(),nv=new T.Vector3();
 for(let i=0;i<pa.count;i++){v.fromBufferAttribute(pa,i).applyMatrix4(inv);nv.fromBufferAttribute(na,i).transformDirection(inv);pa.setXYZ(i,v.x,v.y,v.z);na.setXYZ(i,nv.x,nv.y,nv.z);}
 if(/^m_(head|body|legs|upper)$/.test(x.it.n)){const u=geo.attributes.uv;for(let q=0;q<u.count;q++)u.setX(q,x.it.n==='m_head'?.5+.5*u.getX(q):.5*u.getX(q));}
 const geo2=T.BufferGeometryUtils.mergeVertices(geo,1e-3);log.push(x.it.n+' '+pa.count+' -> '+geo2.attributes.position.count);outMeshes.push({name:x.it.n,geo:geo2});}
/* ---- the new rig: same bone names/hierarchy, fitted pose = bind pose ---- */
BN.forEach(b=>b.updateWorldMatrix(false,false));pl.updateMatrixWorld(true);
const NEWSK=new T.Skeleton(BN);
const meshes=[];for(const o of outMeshes){const sm=new T.SkinnedMesh(o.geo,new T.MeshStandardMaterial({name:o.name}));sm.name=o.name;sm.bind(NEWSK,ref.bindMatrix);meshes.push(sm);}
/* helmet matrix: pack-native units -> rest space (no un-posing any more) ; old Mixamo rest rotations for clip retargeting */
{const hm=meshes.find(m=>m.name==='m_head');const mx={};BN.forEach((b,j)=>{mx[b.name]=[REST_Q[j].x,REST_Q[j].y,REST_Q[j].z,REST_Q[j].w];});if(hm){hm.userData.helmM=Amat.elements.slice();hm.userData.mxRest=mx;}}
/* ---- export: rig + all meshes ---- */
let top=ref.skeleton.bones[0];while(top.parent&&top.parent!==pl)top=top.parent;
pl.children.slice().forEach(c=>{if(c!==top)pl.remove(c);});src.forEach(m=>{if(m.parent)m.parent.remove(m);});
for(const m of meshes){pl.add(m);m.matrix.copy(ref.matrix);m.matrixAutoUpdate=false;m.matrixWorld.copy(ref.matrixWorld);}
pl.updateMatrixWorld(true);
const ex=await new Promise((r,j)=>new T.GLTFExporter().parse(pl,r,{binary:true,onlyVisible:false,includeCustomExtensions:false}));
const u8=new Uint8Array(ex);let s2='';for(let i=0;i<u8.length;i+=32768)s2+=String.fromCharCode.apply(null,u8.subarray(i,i+32768));
return {log,b64:btoa(s2)};}
