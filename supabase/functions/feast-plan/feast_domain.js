(function dartProgram(){function copyProperties(a,b){var s=Object.keys(a)
for(var r=0;r<s.length;r++){var q=s[r]
b[q]=a[q]}}function mixinPropertiesHard(a,b){var s=Object.keys(a)
for(var r=0;r<s.length;r++){var q=s[r]
if(!b.hasOwnProperty(q)){b[q]=a[q]}}}function mixinPropertiesEasy(a,b){Object.assign(b,a)}var z=function(){var s=function(){}
s.prototype={p:{}}
var r=new s()
if(!(Object.getPrototypeOf(r)&&Object.getPrototypeOf(r).p===s.prototype.p))return false
try{if(typeof navigator!="undefined"&&typeof navigator.userAgent=="string"&&navigator.userAgent.indexOf("Chrome/")>=0)return true
if(typeof version=="function"&&version.length==0){var q=version()
if(/^\d+\.\d+\.\d+\.\d+$/.test(q))return true}}catch(p){}return false}()
function inherit(a,b){a.prototype.constructor=a
a.prototype["$i"+a.name]=a
if(b!=null){if(z){Object.setPrototypeOf(a.prototype,b.prototype)
return}var s=Object.create(b.prototype)
copyProperties(a.prototype,s)
a.prototype=s}}function inheritMany(a,b){for(var s=0;s<b.length;s++){inherit(b[s],a)}}function mixinEasy(a,b){mixinPropertiesEasy(b.prototype,a.prototype)
a.prototype.constructor=a}function mixinHard(a,b){mixinPropertiesHard(b.prototype,a.prototype)
a.prototype.constructor=a}function lazy(a,b,c,d){var s=a
a[b]=s
a[c]=function(){if(a[b]===s){a[b]=d()}a[c]=function(){return this[b]}
return a[b]}}function lazyFinal(a,b,c,d){var s=a
a[b]=s
a[c]=function(){if(a[b]===s){var r=d()
if(a[b]!==s){A.kp(b)}a[b]=r}var q=a[b]
a[c]=function(){return q}
return q}}function makeConstList(a,b){if(b!=null)A.c(a,b)
a.$flags=7
return a}function convertToFastObject(a){function t(){}t.prototype=a
new t()
return a}function convertAllToFastObject(a){for(var s=0;s<a.length;++s){convertToFastObject(a[s])}}var y=0
function instanceTearOffGetter(a,b){var s=null
return a?function(c){if(s===null)s=A.f6(b)
return new s(c,this)}:function(){if(s===null)s=A.f6(b)
return new s(this,null)}}function staticTearOffGetter(a){var s=null
return function(){if(s===null)s=A.f6(a).prototype
return s}}var x=0
function tearOffParameters(a,b,c,d,e,f,g,h,i,j){if(typeof h=="number"){h+=x}return{co:a,iS:b,iI:c,rC:d,dV:e,cs:f,fs:g,fT:h,aI:i||0,nDA:j}}function installStaticTearOff(a,b,c,d,e,f,g,h){var s=tearOffParameters(a,true,false,c,d,e,f,g,h,false)
var r=staticTearOffGetter(s)
a[b]=r}function installInstanceTearOff(a,b,c,d,e,f,g,h,i,j){c=!!c
var s=tearOffParameters(a,false,c,d,e,f,g,h,i,!!j)
var r=instanceTearOffGetter(c,s)
a[b]=r}function setOrUpdateInterceptorsByTag(a){var s=v.interceptorsByTag
if(!s){v.interceptorsByTag=a
return}copyProperties(a,s)}function setOrUpdateLeafTags(a){var s=v.leafTags
if(!s){v.leafTags=a
return}copyProperties(a,s)}function updateTypes(a){var s=v.types
var r=s.length
s.push.apply(s,a)
return r}function updateHolder(a,b){copyProperties(b,a)
return a}var hunkHelpers=function(){var s=function(a,b,c,d,e){return function(f,g,h,i){return installInstanceTearOff(f,g,a,b,c,d,[h],i,e,false)}},r=function(a,b,c,d){return function(e,f,g,h){return installStaticTearOff(e,f,a,b,c,[g],h,d)}}
return{inherit:inherit,inheritMany:inheritMany,mixin:mixinEasy,mixinHard:mixinHard,installStaticTearOff:installStaticTearOff,installInstanceTearOff:installInstanceTearOff,_instance_0u:s(0,0,null,["$0"],0),_instance_1u:s(0,1,null,["$1"],0),_instance_2u:s(0,2,null,["$2"],0),_instance_0i:s(1,0,null,["$0"],0),_instance_1i:s(1,1,null,["$1"],0),_instance_2i:s(1,2,null,["$2"],0),_static_0:r(0,null,["$0"],0),_static_1:r(1,null,["$1"],0),_static_2:r(2,null,["$2"],0),makeConstList:makeConstList,lazy:lazy,lazyFinal:lazyFinal,updateHolder:updateHolder,convertToFastObject:convertToFastObject,updateTypes:updateTypes,setOrUpdateInterceptorsByTag:setOrUpdateInterceptorsByTag,setOrUpdateLeafTags:setOrUpdateLeafTags}}()
function initializeDeferredHunk(a){x=v.types.length
a(hunkHelpers,v,w,$)}var J={
fb(a,b,c,d){return{i:a,p:b,e:c,x:d}},
ev(a){var s,r,q,p,o,n="_$dart_js",m=a[v.dispatchPropertyName]
if(m==null)if($.f9==null){A.ke()
m=a[v.dispatchPropertyName]}if(m!=null){s=m.p
if(!1===s)return m.i
if(!0===s)return a
r=Object.getPrototypeOf(a)
if(s===r)return m.i
if(m.e===r)throw A.d(A.fG("Return interceptor for "+A.f(s(a,m))))}q=a.constructor
if(q==null)p=null
else{o=$.dn
if(o==null)o=$.dn=A.eu(n)
p=q[o]}if(p!=null)return p
p=A.kj(a)
if(p!=null)return p
if(typeof a=="function")return B.ad
s=Object.getPrototypeOf(a)
if(s==null)return B.Q
if(s===Object.prototype)return B.Q
if(typeof q=="function"){o=$.dn
if(o==null)o=$.dn=A.eu(n)
Object.defineProperty(q,o,{value:B.t,enumerable:false,writable:true,configurable:true})
return B.t}return B.t},
i2(a,b){if(a<0||a>4294967295)throw A.d(A.a7(a,0,4294967295,"length",null))
return J.i3(new Array(a),b)},
i3(a,b){var s=A.c(a,b.h("m<0>"))
s.$flags=1
return s},
i4(a,b){var s=t.W
return J.fe(s.a(a),s.a(b))},
fs(a){if(a<256)switch(a){case 9:case 10:case 11:case 12:case 13:case 32:case 133:case 160:return!0
default:return!1}switch(a){case 5760:case 8192:case 8193:case 8194:case 8195:case 8196:case 8197:case 8198:case 8199:case 8200:case 8201:case 8202:case 8232:case 8233:case 8239:case 8287:case 12288:case 65279:return!0
default:return!1}},
i5(a,b){var s,r
for(s=a.length;b<s;){r=a.charCodeAt(b)
if(r!==32&&r!==13&&!J.fs(r))break;++b}return b},
i6(a,b){var s,r,q
for(s=a.length;b>0;b=r){r=b-1
if(!(r<s))return A.b(a,r)
q=a.charCodeAt(r)
if(q!==32&&q!==13&&!J.fs(q))break}return b},
aW(a){if(typeof a=="number"){if(Math.floor(a)==a)return J.bw.prototype
return J.cw.prototype}if(typeof a=="string")return J.aH.prototype
if(a==null)return J.bx.prototype
if(typeof a=="boolean")return J.cv.prototype
if(Array.isArray(a))return J.m.prototype
if(typeof a!="object"){if(typeof a=="function")return J.am.prototype
if(typeof a=="symbol")return J.b9.prototype
if(typeof a=="bigint")return J.b7.prototype
return a}if(a instanceof A.k)return a
return J.ev(a)},
az(a){if(typeof a=="string")return J.aH.prototype
if(a==null)return a
if(Array.isArray(a))return J.m.prototype
if(typeof a!="object"){if(typeof a=="function")return J.am.prototype
if(typeof a=="symbol")return J.b9.prototype
if(typeof a=="bigint")return J.b7.prototype
return a}if(a instanceof A.k)return a
return J.ev(a)},
et(a){if(a==null)return a
if(Array.isArray(a))return J.m.prototype
if(typeof a!="object"){if(typeof a=="function")return J.am.prototype
if(typeof a=="symbol")return J.b9.prototype
if(typeof a=="bigint")return J.b7.prototype
return a}if(a instanceof A.k)return a
return J.ev(a)},
k8(a){if(typeof a=="number")return J.aG.prototype
if(a==null)return a
if(!(a instanceof A.k))return J.aR.prototype
return a},
k9(a){if(typeof a=="number")return J.aG.prototype
if(typeof a=="string")return J.aH.prototype
if(a==null)return a
if(!(a instanceof A.k))return J.aR.prototype
return a},
f7(a){if(a==null)return a
if(typeof a!="object"){if(typeof a=="function")return J.am.prototype
if(typeof a=="symbol")return J.b9.prototype
if(typeof a=="bigint")return J.b7.prototype
return a}if(a instanceof A.k)return a
return J.ev(a)},
a9(a,b){if(a==null)return b==null
if(typeof a!="object")return b!=null&&a===b
return J.aW(a).H(a,b)},
hC(a,b){if(typeof b==="number")if(Array.isArray(a)||typeof a=="string"||A.ki(a,a[v.dispatchPropertyName]))if(b>>>0===b&&b<a.length)return a[b]
return J.az(a).i(a,b)},
eC(a){return J.f7(a).aQ(a)},
hD(a,b,c){return J.f7(a).a6(a,b,c)},
hE(a){return J.f7(a).aR(a)},
hF(a,b){return J.et(a).a7(a,b)},
fe(a,b){return J.k9(a).E(a,b)},
hG(a,b){return J.az(a).B(a,b)},
d0(a,b){return J.et(a).D(a,b)},
a1(a){return J.aW(a).gv(a)},
eD(a){return J.az(a).gu(a)},
ff(a){return J.az(a).gC(a)},
w(a){return J.et(a).gq(a)},
aZ(a){return J.az(a).gp(a)},
hH(a){return J.aW(a).gI(a)},
fg(a){return J.k8(a).a3(a)},
b_(a){return J.aW(a).m(a)},
ct:function ct(){},
cv:function cv(){},
bx:function bx(){},
by:function by(){},
as:function as(){},
cH:function cH(){},
aR:function aR(){},
am:function am(){},
b7:function b7(){},
b9:function b9(){},
m:function m(a){this.$ti=a},
cu:function cu(){},
d9:function d9(a){this.$ti=a},
aC:function aC(a,b,c){var _=this
_.a=a
_.b=b
_.c=0
_.d=null
_.$ti=c},
aG:function aG(){},
bw:function bw(){},
cw:function cw(){},
aH:function aH(){}},A={eK:function eK(){},
fm(a,b,c){if(t.O.b(a))return new A.bT(a,b.h("@<0>").A(c).h("bT<1,2>"))
return new A.aD(a,b.h("@<0>").A(c).h("aD<1,2>"))},
ao(a,b){a=a+b&536870911
a=a+((a&524287)<<10)&536870911
return a^a>>>6},
dh(a){a=a+((a&67108863)<<3)&536870911
a^=a>>>11
return a+((a&16383)<<15)&536870911},
jL(a,b,c){return a},
fa(a){var s,r
for(s=$.a4.length,r=0;r<s;++r)if(a===$.a4[r])return!0
return!1},
ic(a,b,c,d){if(t.O.b(a))return new A.bs(a,b,c.h("@<0>").A(d).h("bs<1,2>"))
return new A.aN(a,b,c.h("@<0>").A(d).h("aN<1,2>"))},
ab(a,b,c){return new A.br(a,b,c.h("br<0>"))},
Q(){return new A.ba("No element")},
fr(){return new A.ba("Too many elements")},
au:function au(){},
bn:function bn(a,b){this.a=a
this.$ti=b},
aD:function aD(a,b){this.a=a
this.$ti=b},
bT:function bT(a,b){this.a=a
this.$ti=b},
bS:function bS(){},
ai:function ai(a,b){this.a=a
this.$ti=b},
aE:function aE(a,b){this.a=a
this.$ti=b},
d3:function d3(a,b){this.a=a
this.b=b},
d2:function d2(a){this.a=a},
cD:function cD(a){this.a=a},
dg:function dg(){},
l:function l(){},
V:function V(){},
aM:function aM(a,b,c){var _=this
_.a=a
_.b=b
_.c=0
_.d=null
_.$ti=c},
aN:function aN(a,b,c){this.a=a
this.b=b
this.$ti=c},
bs:function bs(a,b,c){this.a=a
this.b=b
this.$ti=c},
bC:function bC(a,b,c){var _=this
_.a=null
_.b=a
_.c=b
_.$ti=c},
M:function M(a,b,c){this.a=a
this.b=b
this.$ti=c},
bQ:function bQ(a,b,c){this.a=a
this.b=b
this.$ti=c},
bR:function bR(a,b,c){this.a=a
this.b=b
this.$ti=c},
bv:function bv(a,b,c){this.a=a
this.b=b
this.$ti=c},
br:function br(a,b,c){this.a=a
this.b=b
this.$ti=c},
q:function q(a,b,c){var _=this
_.a=a
_.b=b
_.c=-1
_.$ti=c},
aF:function aF(){},
c3:function c3(){},
hQ(){throw A.d(A.dk("Cannot modify constant Set"))},
hm(a){var s=A.hl(a)
if(s!=null)return s
return"minified:"+a},
ki(a,b){var s
if(b!=null){s=b.x
if(s!=null)return s}return t.da.b(a)},
f(a){var s
if(typeof a=="string")return a
if(typeof a=="number"){if(a!==0)return""+a}else if(!0===a)return"true"
else if(!1===a)return"false"
else if(a==null)return"null"
s=J.b_(a)
return s},
cI(a){var s,r=$.fy
if(r==null)r=$.fy=Symbol("identityHashCode")
s=a[r]
if(s==null){s=Math.random()*0x3fffffff|0
a[r]=s}return s},
il(a,b){var s,r=/^\s*[+-]?((0x[a-f0-9]+)|(\d+)|([a-z0-9]+))\s*$/i.exec(a)
if(r==null)return null
if(3>=r.length)return A.b(r,3)
s=r[3]
if(s!=null)return parseInt(a,10)
if(r[2]!=null)return parseInt(a,16)
return null},
cJ(a){var s,r,q,p
if(a instanceof A.k)return A.Y(A.aA(a),null)
s=J.aW(a)
if(s===B.ac||s===B.ae||t.cB.b(a)){r=B.w(a)
if(r!=="Object"&&r!=="")return r
q=a.constructor
if(typeof q=="function"){p=q.name
if(typeof p=="string"&&p!=="Object"&&p!=="")return p}}return A.Y(A.aA(a),null)},
fz(a){var s,r,q
if(a==null||typeof a=="number"||A.dH(a))return J.b_(a)
if(typeof a=="string")return JSON.stringify(a)
if(a instanceof A.U)return a.m(0)
if(a instanceof A.ae)return a.aO(!0)
s=$.hB()
for(r=0;r<1;++r){q=s[r].bC(a)
if(q!=null)return q}return"Instance of '"+A.cJ(a)+"'"},
im(a,b,c){var s,r,q,p
if(c<=500&&b===0&&c===a.length)return String.fromCharCode.apply(null,a)
for(s=b,r="";s<c;s=q){q=s+500
p=q<c?q:c
r+=String.fromCharCode.apply(null,a.subarray(s,p))}return r},
R(a){var s
if(a<=65535)return String.fromCharCode(a)
if(a<=1114111){s=a-65536
return String.fromCharCode((B.b.aN(s,10)|55296)>>>0,s&1023|56320)}throw A.d(A.a7(a,0,1114111,null,null))},
fA(a,b,c,d,e,f,g,h,i){var s,r,q,p=b-1
if(0<=a&&a<100){a+=400
p-=4800}s=B.b.a4(h,1000)
g+=B.b.P(h-s,1000)
r=i?Date.UTC(a,p,c,d,e,f,g):new Date(a,p,c,d,e,f,g).valueOf()
q=!0
if(!isNaN(r))if(!(r<-864e13))if(!(r>864e13))q=r===864e13&&s!==0
if(q)return null
return r},
a3(a){if(a.date===void 0)a.date=new Date(a.a)
return a.date},
eS(a){return a.c?A.a3(a).getUTCFullYear()+0:A.a3(a).getFullYear()+0},
eR(a){return a.c?A.a3(a).getUTCMonth()+1:A.a3(a).getMonth()+1},
eQ(a){return a.c?A.a3(a).getUTCDate()+0:A.a3(a).getDate()+0},
ih(a){return a.c?A.a3(a).getUTCHours()+0:A.a3(a).getHours()+0},
ij(a){return a.c?A.a3(a).getUTCMinutes()+0:A.a3(a).getMinutes()+0},
ik(a){return a.c?A.a3(a).getUTCSeconds()+0:A.a3(a).getSeconds()+0},
ii(a){return a.c?A.a3(a).getUTCMilliseconds()+0:A.a3(a).getMilliseconds()+0},
kc(a){throw A.d(A.jK(a))},
b(a,b){if(a==null)J.aZ(a)
throw A.d(A.dZ(a,b))},
dZ(a,b){var s,r="index"
if(!A.dI(b))return new A.af(!0,b,r,null)
s=J.aZ(a)
if(b<0||b>=s)return A.eH(b,s,a,r)
return A.io(b,r)},
jR(a,b,c){if(a>c)return A.a7(a,0,c,"start",null)
if(b!=null)if(b<a||b>c)return A.a7(b,a,c,"end",null)
return new A.af(!0,b,"end",null)},
jK(a){return new A.af(!0,a,null,null)},
d(a){return A.N(a,new Error())},
N(a,b){var s
if(a==null)a=new A.bO()
b.dartException=a
s=A.kq
if("defineProperty" in Object){Object.defineProperty(b,"message",{get:s})
b.name=""}else b.toString=s
return b},
kq(){return J.b_(this.dartException)},
p(a,b){throw A.N(a,b==null?new Error():b)},
Z(a,b,c){var s
if(b==null)b=0
if(c==null)c=0
s=Error()
A.p(A.j2(a,b,c),s)},
j2(a,b,c){var s,r,q,p,o,n,m,l,k
if(typeof b=="string")s=b
else{r="[]=;add;removeWhere;retainWhere;removeRange;setRange;setInt8;setInt16;setInt32;setUint8;setUint16;setUint32;setFloat32;setFloat64".split(";")
q=r.length
p=b
if(p>q){c=p/q|0
p%=q}s=r[p]}o=typeof c=="string"?c:"modify;remove from;add to".split(";")[c]
n=t.j.b(a)?"list":"ByteData"
m=a.$flags|0
l="a "
if((m&4)!==0)k="constant "
else if((m&2)!==0){k="unmodifiable "
l="an "}else k=(m&1)!==0?"fixed-length ":""
return new A.bP("'"+s+"': Cannot "+o+" "+l+k+n)},
e(a){throw A.d(A.O(a))},
ap(a){var s,r,q,p,o,n
a=A.ko(a.replace(String({}),"$receiver$"))
s=a.match(/\\\$[a-zA-Z]+\\\$/g)
if(s==null)s=A.c([],t.s)
r=s.indexOf("\\$arguments\\$")
q=s.indexOf("\\$argumentsExpr\\$")
p=s.indexOf("\\$expr\\$")
o=s.indexOf("\\$method\\$")
n=s.indexOf("\\$receiver\\$")
return new A.di(a.replace(new RegExp("\\\\\\$arguments\\\\\\$","g"),"((?:x|[^x])*)").replace(new RegExp("\\\\\\$argumentsExpr\\\\\\$","g"),"((?:x|[^x])*)").replace(new RegExp("\\\\\\$expr\\\\\\$","g"),"((?:x|[^x])*)").replace(new RegExp("\\\\\\$method\\\\\\$","g"),"((?:x|[^x])*)").replace(new RegExp("\\\\\\$receiver\\\\\\$","g"),"((?:x|[^x])*)"),r,q,p,o,n)},
dj(a){return function($expr$){var $argumentsExpr$="$arguments$"
try{$expr$.$method$($argumentsExpr$)}catch(s){return s.message}}(a)},
fF(a){return function($expr$){try{$expr$.$method$}catch(s){return s.message}}(a)},
eL(a,b){var s=b==null,r=s?null:b.method
return new A.cy(a,r,s?null:b.receiver)},
bm(a){if(a==null)return new A.de(a)
if(typeof a!=="object")return a
if("dartException" in a)return A.aY(a,a.dartException)
return A.jJ(a)},
aY(a,b){if(t.c.b(b))if(b.$thrownJsError==null)b.$thrownJsError=a
return b},
jJ(a){var s,r,q,p,o,n,m,l,k,j,i,h,g
if(!("message" in a))return a
s=a.message
if("number" in a&&typeof a.number=="number"){r=a.number
q=r&65535
if((B.b.aN(r,16)&8191)===10)switch(q){case 438:return A.aY(a,A.eL(A.f(s)+" (Error "+q+")",null))
case 445:case 5007:A.f(s)
return A.aY(a,new A.bJ())}}if(a instanceof TypeError){p=$.hq()
o=$.hr()
n=$.hs()
m=$.ht()
l=$.hw()
k=$.hx()
j=$.hv()
$.hu()
i=$.hz()
h=$.hy()
g=p.K(s)
if(g!=null)return A.aY(a,A.eL(A.C(s),g))
else{g=o.K(s)
if(g!=null){g.method="call"
return A.aY(a,A.eL(A.C(s),g))}else if(n.K(s)!=null||m.K(s)!=null||l.K(s)!=null||k.K(s)!=null||j.K(s)!=null||m.K(s)!=null||i.K(s)!=null||h.K(s)!=null){A.C(s)
return A.aY(a,new A.bJ())}}return A.aY(a,new A.cO(typeof s=="string"?s:""))}if(a instanceof RangeError){if(typeof s=="string"&&s.indexOf("call stack")!==-1)return new A.bN()
s=function(b){try{return String(b)}catch(f){}return null}(a)
return A.aY(a,new A.af(!1,null,null,typeof s=="string"?s.replace(/^RangeError:\s*/,""):s))}if(typeof InternalError=="function"&&a instanceof InternalError)if(typeof s=="string"&&s==="too much recursion")return new A.bN()
return a},
hg(a){if(a==null)return J.a1(a)
if(typeof a=="object")return A.cI(a)
return J.a1(a)},
k6(a,b){var s,r,q,p=a.length
for(s=0;s<p;s=q){r=s+1
q=r+1
b.n(0,a[s],a[r])}return b},
k7(a,b){var s,r=a.length
for(s=0;s<r;++s)b.j(0,a[s])
return b},
jg(a,b,c,d,e,f){t.Y.a(a)
switch(A.S(b)){case 0:return a.$0()
case 1:return a.$1(c)
case 2:return a.$2(c,d)
case 3:return a.$3(c,d,e)
case 4:return a.$4(c,d,e,f)}throw A.d(new A.dm("Unsupported number of arguments for wrapped closure"))},
jN(a,b){var s=a.$identity
if(!!s)return s
s=A.jO(a,b)
a.$identity=s
return s},
jO(a,b){var s
switch(b){case 0:s=a.$0
break
case 1:s=a.$1
break
case 2:s=a.$2
break
case 3:s=a.$3
break
case 4:s=a.$4
break
default:s=null}if(s!=null)return s.bind(a)
return function(c,d,e){return function(f,g,h,i){return e(c,d,f,g,h,i)}}(a,b,A.jg)},
hP(a2){var s,r,q,p,o,n,m,l,k,j,i=a2.co,h=a2.iS,g=a2.iI,f=a2.nDA,e=a2.aI,d=a2.fs,c=a2.cs,b=d[0],a=c[0],a0=i[b],a1=a2.fT
a1.toString
s=h?Object.create(new A.cL().constructor.prototype):Object.create(new A.b0(null,null).constructor.prototype)
s.$initialize=s.constructor
r=h?function static_tear_off(){this.$initialize()}:function tear_off(a3,a4){this.$initialize(a3,a4)}
s.constructor=r
r.prototype=s
s.$_name=b
s.$_target=a0
q=!h
if(q)p=A.fn(b,a0,g,f)
else{s.$static_name=b
p=a0}s.$S=A.hL(a1,h,g)
s[a]=p
for(o=p,n=1;n<d.length;++n){m=d[n]
if(typeof m=="string"){l=i[m]
k=m
m=l}else k=""
j=c[n]
if(j!=null){if(q)m=A.fn(k,m,g,f)
s[j]=m}if(n===e)o=m}s.$C=o
s.$R=a2.rC
s.$D=a2.dV
return r},
hL(a,b,c){if(typeof a=="number")return a
if(typeof a=="string"){if(b)throw A.d("Cannot compute signature for static tearoff.")
return function(d,e){return function(){return e(this,d)}}(a,A.hJ)}throw A.d("Error in functionType of tearoff")},
hM(a,b,c,d){var s=A.fk
switch(b?-1:a){case 0:return function(e,f){return function(){return f(this)[e]()}}(c,s)
case 1:return function(e,f){return function(g){return f(this)[e](g)}}(c,s)
case 2:return function(e,f){return function(g,h){return f(this)[e](g,h)}}(c,s)
case 3:return function(e,f){return function(g,h,i){return f(this)[e](g,h,i)}}(c,s)
case 4:return function(e,f){return function(g,h,i,j){return f(this)[e](g,h,i,j)}}(c,s)
case 5:return function(e,f){return function(g,h,i,j,k){return f(this)[e](g,h,i,j,k)}}(c,s)
default:return function(e,f){return function(){return e.apply(f(this),arguments)}}(d,s)}},
fn(a,b,c,d){if(c)return A.hO(a,b,d)
return A.hM(b.length,d,a,b)},
hN(a,b,c,d){var s=A.fk,r=A.hK
switch(b?-1:a){case 0:throw A.d(new A.cK("Intercepted function with no arguments."))
case 1:return function(e,f,g){return function(){return f(this)[e](g(this))}}(c,r,s)
case 2:return function(e,f,g){return function(h){return f(this)[e](g(this),h)}}(c,r,s)
case 3:return function(e,f,g){return function(h,i){return f(this)[e](g(this),h,i)}}(c,r,s)
case 4:return function(e,f,g){return function(h,i,j){return f(this)[e](g(this),h,i,j)}}(c,r,s)
case 5:return function(e,f,g){return function(h,i,j,k){return f(this)[e](g(this),h,i,j,k)}}(c,r,s)
case 6:return function(e,f,g){return function(h,i,j,k,l){return f(this)[e](g(this),h,i,j,k,l)}}(c,r,s)
default:return function(e,f,g){return function(){var q=[g(this)]
Array.prototype.push.apply(q,arguments)
return e.apply(f(this),q)}}(d,r,s)}},
hO(a,b,c){var s,r
if($.fi==null)$.fi=A.fh("interceptor")
if($.fj==null)$.fj=A.fh("receiver")
s=b.length
r=A.hN(s,c,a,b)
return r},
f6(a){return A.hP(a)},
hJ(a,b){return A.c2(v.typeUniverse,A.aA(a.a),b)},
fk(a){return a.a},
hK(a){return a.b},
fh(a){var s,r,q,p=new A.b0("receiver","interceptor"),o=Object.getOwnPropertyNames(p)
o.$flags=1
s=o
for(o=s.length,r=0;r<o;++r){q=s[r]
if(p[q]===a)return q}throw A.d(A.d1("Field name "+a+" not found."))},
eu(a){return v.getIsolateTag(a)},
kL(a,b,c){Object.defineProperty(a,b,{value:c,enumerable:false,writable:true,configurable:true})},
kj(a){var s,r,q,p,o,n=A.C($.hd.$1(a)),m=$.e_[n]
if(m!=null){Object.defineProperty(a,v.dispatchPropertyName,{value:m,enumerable:false,writable:true,configurable:true})
return m.i}s=$.ez[n]
if(s!=null)return s
r=v.interceptorsByTag[n]
if(r==null){q=A.fY($.h8.$2(a,n))
if(q!=null){m=$.e_[q]
if(m!=null){Object.defineProperty(a,v.dispatchPropertyName,{value:m,enumerable:false,writable:true,configurable:true})
return m.i}s=$.ez[q]
if(s!=null)return s
r=v.interceptorsByTag[q]
n=q}}if(r==null)return null
s=r.prototype
p=n[0]
if(p==="!"){m=A.eA(s)
$.e_[n]=m
Object.defineProperty(a,v.dispatchPropertyName,{value:m,enumerable:false,writable:true,configurable:true})
return m.i}if(p==="~"){$.ez[n]=s
return s}if(p==="-"){o=A.eA(s)
Object.defineProperty(Object.getPrototypeOf(a),v.dispatchPropertyName,{value:o,enumerable:false,writable:true,configurable:true})
return o.i}if(p==="+")return A.hh(a,s)
if(p==="*")throw A.d(A.fG(n))
if(v.leafTags[n]===true){o=A.eA(s)
Object.defineProperty(Object.getPrototypeOf(a),v.dispatchPropertyName,{value:o,enumerable:false,writable:true,configurable:true})
return o.i}else return A.hh(a,s)},
hh(a,b){var s=Object.getPrototypeOf(a)
Object.defineProperty(s,v.dispatchPropertyName,{value:J.fb(b,s,null,null),enumerable:false,writable:true,configurable:true})
return b},
eA(a){return J.fb(a,!1,null,!!a.$ib8)},
kl(a,b,c){var s=b.prototype
if(v.leafTags[a]===true)return A.eA(s)
else return J.fb(s,c,null,null)},
ke(){if(!0===$.f9)return
$.f9=!0
A.kf()},
kf(){var s,r,q,p,o,n,m,l
$.e_=Object.create(null)
$.ez=Object.create(null)
A.kd()
s=v.interceptorsByTag
r=Object.getOwnPropertyNames(s)
if(typeof window!="undefined"){window
q=function(){}
for(p=0;p<r.length;++p){o=r[p]
n=$.hi.$1(o)
if(n!=null){m=A.kl(o,s[o],n)
if(m!=null){Object.defineProperty(n,v.dispatchPropertyName,{value:m,enumerable:false,writable:true,configurable:true})
q.prototype=n}}}}for(p=0;p<r.length;++p){o=r[p]
if(/^[A-Za-z_]/.test(o)){l=s[o]
s["!"+o]=l
s["~"+o]=l
s["-"+o]=l
s["+"+o]=l
s["*"+o]=l}}},
kd(){var s,r,q,p,o,n,m=B.S()
m=A.bh(B.T,A.bh(B.U,A.bh(B.x,A.bh(B.x,A.bh(B.V,A.bh(B.W,A.bh(B.X(B.w),m)))))))
if(typeof dartNativeDispatchHooksTransformer!="undefined"){s=dartNativeDispatchHooksTransformer
if(typeof s=="function")s=[s]
if(Array.isArray(s))for(r=0;r<s.length;++r){q=s[r]
if(typeof q=="function")m=q(m)||m}}p=m.getTag
o=m.getUnknownTag
n=m.prototypeForTag
$.hd=new A.ew(p)
$.h8=new A.ex(o)
$.hi=new A.ey(n)},
bh(a,b){return a(b)||b},
iF(a,b){var s,r
for(s=0;s<a.length;++s){r=a[s]
if(!(s<b.length))return A.b(b,s)
if(!J.a9(r,b[s]))return!1}return!0},
jQ(a,b){var s=b.length,r=v.rttc[""+s+";"+a]
if(r==null)return null
if(s===0)return r
if(s===r.length)return r.apply(null,b)
return r(b)},
i7(a,b,c,d,e,f){var s=b?"m":"",r=c?"":"i",q=d?"u":"",p=e?"s":"",o=function(g,h){try{return new RegExp(g,h)}catch(n){return n}}(a,s+r+q+p+f)
if(o instanceof RegExp)return o
throw A.d(A.D("Illegal RegExp pattern ("+String(o)+")",a))},
ko(a){if(/[[\]{}()*+?.\\^$|]/.test(a))return a.replace(/[[\]{}()*+?.\\^$|]/g,"\\$&")
return a},
E:function E(a,b){this.a=a
this.b=b},
bW:function bW(a,b){this.a=a
this.b=b},
bd:function bd(a,b){this.a=a
this.b=b},
bX:function bX(a){this.a=a},
bo:function bo(){},
aj:function aj(a,b,c){this.a=a
this.b=b
this.$ti=c},
aS:function aS(a,b){this.a=a
this.$ti=b},
aT:function aT(a,b,c){var _=this
_.a=a
_.b=b
_.c=0
_.d=null
_.$ti=c},
bp:function bp(){},
bq:function bq(a,b,c){this.a=a
this.b=b
this.$ti=c},
cs:function cs(){},
b6:function b6(a,b){this.a=a
this.$ti=b},
bL:function bL(){},
di:function di(a,b,c,d,e,f){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e
_.f=f},
bJ:function bJ(){},
cy:function cy(a,b,c){this.a=a
this.b=b
this.c=c},
cO:function cO(a){this.a=a},
de:function de(a){this.a=a},
U:function U(){},
ca:function ca(){},
cb:function cb(){},
cM:function cM(){},
cL:function cL(){},
b0:function b0(a,b){this.a=a
this.b=b},
cK:function cK(a){this.a=a},
an:function an(a){var _=this
_.a=0
_.f=_.e=_.d=_.c=_.b=null
_.r=0
_.$ti=a},
da:function da(a,b){this.a=a
this.b=b
this.c=null},
aK:function aK(a,b){this.a=a
this.$ti=b},
bA:function bA(a,b,c,d){var _=this
_.a=a
_.b=b
_.c=c
_.d=null
_.$ti=d},
bB:function bB(a,b){this.a=a
this.$ti=b},
aL:function aL(a,b,c,d){var _=this
_.a=a
_.b=b
_.c=c
_.d=null
_.$ti=d},
aI:function aI(a,b){this.a=a
this.$ti=b},
aJ:function aJ(a,b,c,d){var _=this
_.a=a
_.b=b
_.c=c
_.d=null
_.$ti=d},
ew:function ew(a){this.a=a},
ex:function ex(a){this.a=a},
ey:function ey(a){this.a=a},
ae:function ae(){},
av:function av(){},
bc:function bc(){},
cx:function cx(a,b){var _=this
_.a=a
_.b=b
_.e=_.d=_.c=null},
ds:function ds(a){this.b=a},
dC(a,b,c){},
fZ(a){return a},
id(a,b,c){var s
A.dC(a,b,c)
s=new DataView(a,b)
return s},
ie(a){return new Uint16Array(a)},
ig(a,b,c){var s
A.dC(a,b,c)
s=new Uint8Array(a,b)
return s},
f2(a,b,c){if(a>>>0!==a||a>=c)throw A.d(A.dZ(b,a))},
j_(a,b,c){var s
if(!(a>>>0!==a))s=b>>>0!==b||a>b||b>c
else s=!0
if(s)throw A.d(A.jR(a,b,c))
return b},
aO:function aO(){},
bE:function bE(){},
dw:function dw(a){this.a=a},
cF:function cF(){},
ah:function ah(){},
bD:function bD(){},
bF:function bF(){},
bG:function bG(){},
bH:function bH(){},
bU:function bU(){},
bV:function bV(){},
eU(a,b){var s=b.c
return s==null?b.c=A.c0(a,"fq",[b.x]):s},
fD(a){var s=a.w
if(s===6||s===7)return A.fD(a.x)
return s===11||s===12},
iq(a){return a.as},
kn(a,b){var s,r=b.length
for(s=0;s<r;++s)if(!a[s].b(b[s]))return!1
return!0},
ay(a){return A.dv(v.typeUniverse,a,!1)},
kh(a,b){var s,r,q,p,o
if(a==null)return null
s=b.y
r=a.Q
if(r==null)r=a.Q=new Map()
q=b.as
p=r.get(q)
if(p!=null)return p
o=A.ax(v.typeUniverse,a.x,s,0)
r.set(q,o)
return o},
ax(a1,a2,a3,a4){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c,b,a,a0=a2.w
switch(a0){case 5:case 1:case 2:case 3:case 4:return a2
case 6:s=a2.x
r=A.ax(a1,s,a3,a4)
if(r===s)return a2
return A.fP(a1,r,!0)
case 7:s=a2.x
r=A.ax(a1,s,a3,a4)
if(r===s)return a2
return A.fO(a1,r,!0)
case 8:q=a2.y
p=A.bg(a1,q,a3,a4)
if(p===q)return a2
return A.c0(a1,a2.x,p)
case 9:o=a2.x
n=A.ax(a1,o,a3,a4)
m=a2.y
l=A.bg(a1,m,a3,a4)
if(n===o&&l===m)return a2
return A.eZ(a1,n,l)
case 10:k=a2.x
j=a2.y
i=A.bg(a1,j,a3,a4)
if(i===j)return a2
return A.fQ(a1,k,i)
case 11:h=a2.x
g=A.ax(a1,h,a3,a4)
f=a2.y
e=A.jG(a1,f,a3,a4)
if(g===h&&e===f)return a2
return A.fN(a1,g,e)
case 12:d=a2.y
a4+=d.length
c=A.bg(a1,d,a3,a4)
o=a2.x
n=A.ax(a1,o,a3,a4)
if(c===d&&n===o)return a2
return A.f_(a1,n,c,!0)
case 13:b=a2.x
if(b<a4)return a2
a=a3[b-a4]
if(a==null)return a2
return a
default:throw A.d(A.c9("Attempted to substitute unexpected RTI kind "+a0))}},
bg(a,b,c,d){var s,r,q,p,o=b.length,n=A.dy(o)
for(s=!1,r=0;r<o;++r){q=b[r]
p=A.ax(a,q,c,d)
if(p!==q)s=!0
n[r]=p}return s?n:b},
jH(a,b,c,d){var s,r,q,p,o,n,m=b.length,l=A.dy(m)
for(s=!1,r=0;r<m;r+=3){q=b[r]
p=b[r+1]
o=b[r+2]
n=A.ax(a,o,c,d)
if(n!==o)s=!0
l.splice(r,3,q,p,n)}return s?l:b},
jG(a,b,c,d){var s,r=b.a,q=A.bg(a,r,c,d),p=b.b,o=A.bg(a,p,c,d),n=b.c,m=A.jH(a,n,c,d)
if(q===r&&o===p&&m===n)return b
s=new A.cR()
s.a=q
s.b=o
s.c=m
return s},
c(a,b){a[v.arrayRti]=b
return a},
dY(a){var s=a.$S
if(s!=null){if(typeof s=="number")return A.kb(s)
return a.$S()}return null},
kg(a,b){var s
if(A.fD(b))if(a instanceof A.U){s=A.dY(a)
if(s!=null)return s}return A.aA(a)},
aA(a){if(a instanceof A.k)return A.j(a)
if(Array.isArray(a))return A.B(a)
return A.f3(J.aW(a))},
B(a){var s=a[v.arrayRti],r=t.b
if(s==null)return r
if(s.constructor!==r.constructor)return r
return s},
j(a){var s=a.$ti
return s!=null?s:A.f3(a)},
f3(a){var s=a.constructor,r=s.$ccache
if(r!=null)return r
return A.je(a,s)},
je(a,b){var s=a instanceof A.U?Object.getPrototypeOf(Object.getPrototypeOf(a)).constructor:b,r=A.iO(v.typeUniverse,s.name)
b.$ccache=r
return r},
kb(a){var s,r=v.types,q=r[a]
if(typeof q=="string"){s=A.dv(v.typeUniverse,q,!1)
r[a]=s
return s}return q},
ka(a){return A.aq(A.j(a))},
f8(a){var s=A.dY(a)
return A.aq(s==null?A.aA(a):s)},
f4(a){var s
if(a instanceof A.ae)return A.jS(a.$r,a.ai())
s=a instanceof A.U?A.dY(a):null
if(s!=null)return s
if(t.bW.b(a))return J.hH(a).a
if(Array.isArray(a))return A.B(a)
return A.aA(a)},
aq(a){var s=a.r
return s==null?a.r=new A.du(a):s},
jS(a,b){var s,r,q=b,p=q.length
if(p===0)return t.F
if(0>=p)return A.b(q,0)
s=A.c2(v.typeUniverse,A.f4(q[0]),"@<0>")
for(r=1;r<p;++r){if(!(r<q.length))return A.b(q,r)
s=A.fS(v.typeUniverse,s,A.f4(q[r]))}return A.c2(v.typeUniverse,s,a)},
c7(a){return A.aq(A.dv(v.typeUniverse,a,!1))},
jd(a){var s=this
s.b=A.jF(s)
return s.b(a)},
jF(a){var s,r,q,p,o
if(a===t.K)return A.jm
if(A.aX(a))return A.js
s=a.w
if(s===6)return A.j8
if(s===1)return A.h4
if(s===7)return A.jh
r=A.jE(a)
if(r!=null)return r
if(s===8){q=a.x
if(a.y.every(A.aX)){a.f="$i"+q
if(q==="t")return A.jk
if(a===t.m)return A.jj
return A.jr}}else if(s===10){p=A.jQ(a.x,a.y)
o=p==null?A.h4:p
return o==null?A.fX(o):o}return A.j6},
jE(a){if(a.w===8){if(a===t.S)return A.dI
if(a===t.i||a===t.H)return A.jl
if(a===t.N)return A.jq
if(a===t.y)return A.dH}return null},
jc(a){var s=this,r=A.j5
if(A.aX(s))r=A.iY
else if(s===t.K)r=A.fX
else if(A.bk(s)){r=A.j7
if(s===t.a3)r=A.iV
else if(s===t.aD)r=A.fY
else if(s===t.cG)r=A.iS
else if(s===t.ae)r=A.fW
else if(s===t.dd)r=A.iU
else if(s===t.aQ)r=A.iX}else if(s===t.S)r=A.S
else if(s===t.N)r=A.C
else if(s===t.y)r=A.iR
else if(s===t.H)r=A.fV
else if(s===t.i)r=A.iT
else if(s===t.m)r=A.iW
s.a=r
return s.a(a)},
j6(a){var s=this
if(a==null)return A.bk(s)
return A.he(v.typeUniverse,A.kg(a,s),s)},
j8(a){if(a==null)return!0
return this.x.b(a)},
jr(a){var s,r=this
if(a==null)return A.bk(r)
s=r.f
if(a instanceof A.k)return!!a[s]
return!!J.aW(a)[s]},
jk(a){var s,r=this
if(a==null)return A.bk(r)
if(typeof a!="object")return!1
if(Array.isArray(a))return!0
s=r.f
if(a instanceof A.k)return!!a[s]
return!!J.aW(a)[s]},
jj(a){var s=this
if(a==null)return!1
if(typeof a=="object"){if(a instanceof A.k)return!!a[s.f]
return!0}if(typeof a=="function")return!0
return!1},
h3(a){if(typeof a=="object"){if(a instanceof A.k)return t.m.b(a)
return!0}if(typeof a=="function")return!0
return!1},
j5(a){var s=this
if(a==null){if(A.bk(s))return a}else if(s.b(a))return a
throw A.N(A.h_(a,s),new Error())},
j7(a){var s=this
if(a==null||s.b(a))return a
throw A.N(A.h_(a,s),new Error())},
h_(a,b){return new A.bf("TypeError: "+A.fH(a,A.Y(b,null)))},
jM(a,b,c,d){if(A.he(v.typeUniverse,a,b))return a
throw A.N(A.iG("The type argument '"+A.Y(a,null)+"' is not a subtype of the type variable bound '"+A.Y(b,null)+"' of type variable '"+c+"' in '"+d+"'."),new Error())},
fH(a,b){return A.ch(a)+": type '"+A.Y(A.f4(a),null)+"' is not a subtype of type '"+b+"'"},
iG(a){return new A.bf("TypeError: "+a)},
a8(a,b){return new A.bf("TypeError: "+A.fH(a,b))},
jh(a){var s=this
return s.x.b(a)||A.eU(v.typeUniverse,s).b(a)},
jm(a){return a!=null},
fX(a){if(a!=null)return a
throw A.N(A.a8(a,"Object"),new Error())},
js(a){return!0},
iY(a){return a},
h4(a){return!1},
dH(a){return!0===a||!1===a},
iR(a){if(!0===a)return!0
if(!1===a)return!1
throw A.N(A.a8(a,"bool"),new Error())},
iS(a){if(!0===a)return!0
if(!1===a)return!1
if(a==null)return a
throw A.N(A.a8(a,"bool?"),new Error())},
iT(a){if(typeof a=="number")return a
throw A.N(A.a8(a,"double"),new Error())},
iU(a){if(typeof a=="number")return a
if(a==null)return a
throw A.N(A.a8(a,"double?"),new Error())},
dI(a){return typeof a=="number"&&Math.floor(a)===a},
S(a){if(typeof a=="number"&&Math.floor(a)===a)return a
throw A.N(A.a8(a,"int"),new Error())},
iV(a){if(typeof a=="number"&&Math.floor(a)===a)return a
if(a==null)return a
throw A.N(A.a8(a,"int?"),new Error())},
jl(a){return typeof a=="number"},
fV(a){if(typeof a=="number")return a
throw A.N(A.a8(a,"num"),new Error())},
fW(a){if(typeof a=="number")return a
if(a==null)return a
throw A.N(A.a8(a,"num?"),new Error())},
jq(a){return typeof a=="string"},
C(a){if(typeof a=="string")return a
throw A.N(A.a8(a,"String"),new Error())},
fY(a){if(typeof a=="string")return a
if(a==null)return a
throw A.N(A.a8(a,"String?"),new Error())},
iW(a){if(A.h3(a))return a
throw A.N(A.a8(a,"JSObject"),new Error())},
iX(a){if(a==null)return a
if(A.h3(a))return a
throw A.N(A.a8(a,"JSObject?"),new Error())},
h6(a,b){var s,r,q
for(s="",r="",q=0;q<a.length;++q,r=", ")s+=r+A.Y(a[q],b)
return s},
jB(a,b){var s,r,q,p,o,n,m=a.x,l=a.y
if(""===m)return"("+A.h6(l,b)+")"
s=l.length
r=m.split(",")
q=r.length-s
for(p="(",o="",n=0;n<s;++n,o=", "){p+=o
if(q===0)p+="{"
p+=A.Y(l[n],b)
if(q>=0)p+=" "+r[q];++q}return p+"})"},
h0(a3,a4,a5){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c,b,a,a0,a1=", ",a2=null
if(a5!=null){s=a5.length
if(a4==null)a4=A.c([],t.s)
else a2=a4.length
r=a4.length
for(q=s;q>0;--q)B.a.j(a4,"T"+(r+q))
for(p=t.X,o="<",n="",q=0;q<s;++q,n=a1){m=a4.length
l=m-1-q
if(!(l>=0))return A.b(a4,l)
o=o+n+a4[l]
k=a5[q]
j=k.w
if(!(j===2||j===3||j===4||j===5||k===p))o+=" extends "+A.Y(k,a4)}o+=">"}else o=""
p=a3.x
i=a3.y
h=i.a
g=h.length
f=i.b
e=f.length
d=i.c
c=d.length
b=A.Y(p,a4)
for(a="",a0="",q=0;q<g;++q,a0=a1)a+=a0+A.Y(h[q],a4)
if(e>0){a+=a0+"["
for(a0="",q=0;q<e;++q,a0=a1)a+=a0+A.Y(f[q],a4)
a+="]"}if(c>0){a+=a0+"{"
for(a0="",q=0;q<c;q+=3,a0=a1){a+=a0
if(d[q+1])a+="required "
a+=A.Y(d[q+2],a4)+" "+d[q]}a+="}"}if(a2!=null){a4.toString
a4.length=a2}return o+"("+a+") => "+b},
Y(a,b){var s,r,q,p,o,n,m,l=a.w
if(l===5)return"erased"
if(l===2)return"dynamic"
if(l===3)return"void"
if(l===1)return"Never"
if(l===4)return"any"
if(l===6){s=a.x
r=A.Y(s,b)
q=s.w
return(q===11||q===12?"("+r+")":r)+"?"}if(l===7)return"FutureOr<"+A.Y(a.x,b)+">"
if(l===8){p=A.jI(a.x)
o=a.y
return o.length>0?p+("<"+A.h6(o,b)+">"):p}if(l===10)return A.jB(a,b)
if(l===11)return A.h0(a,b,null)
if(l===12)return A.h0(a.x,b,a.y)
if(l===13){n=a.x
m=b.length
n=m-1-n
if(!(n>=0&&n<m))return A.b(b,n)
return b[n]}return"?"},
jI(a){var s=A.hl(a)
if(s!=null)return s
return"minified:"+a},
iP(a,b){var s=a.tR[b]
while(typeof s=="string")s=a.tR[s]
return s},
iO(a,b){var s,r,q,p,o,n=a.eT,m=n[b]
if(m==null)return A.dv(a,b,!1)
else if(typeof m=="number"){s=m
r=A.c1(a,5,"#")
q=A.dy(s)
for(p=0;p<s;++p)q[p]=r
o=A.c0(a,b,q)
n[b]=o
return o}else return m},
iN(a,b){return A.fT(a.tR,b)},
iM(a,b){return A.fT(a.eT,b)},
dv(a,b,c){var s,r=a.eC,q=r.get(b)
if(q!=null)return q
s=A.fR(a,null,b,!1)
r.set(b,s)
return s},
c2(a,b,c){var s,r,q=b.z
if(q==null)q=b.z=new Map()
s=q.get(c)
if(s!=null)return s
r=A.fR(a,b,c,!0)
q.set(c,r)
return r},
fS(a,b,c){var s,r,q,p=b.Q
if(p==null)p=b.Q=new Map()
s=c.as
r=p.get(s)
if(r!=null)return r
q=A.eZ(a,b,c.w===9?c.y:[c])
p.set(s,q)
return q},
fR(a,b,c,d){return A.iD(A.ix(a,b,c,d))},
aw(a,b){b.a=A.jc
b.b=A.jd
return b},
c1(a,b,c){var s,r,q=a.eC.get(c)
if(q!=null)return q
s=new A.ac(null,null)
s.w=b
s.as=c
r=A.aw(a,s)
a.eC.set(c,r)
return r},
fP(a,b,c){var s,r=b.as+"?",q=a.eC.get(r)
if(q!=null)return q
s=A.iK(a,b,r,c)
a.eC.set(r,s)
return s},
iK(a,b,c,d){var s,r,q
if(d){s=b.w
r=!0
if(!A.aX(b))if(!(b===t.P||b===t.T))if(s!==6)r=s===7&&A.bk(b.x)
if(r)return b
else if(s===1)return t.P}q=new A.ac(null,null)
q.w=6
q.x=b
q.as=c
return A.aw(a,q)},
fO(a,b,c){var s,r=b.as+"/",q=a.eC.get(r)
if(q!=null)return q
s=A.iI(a,b,r,c)
a.eC.set(r,s)
return s},
iI(a,b,c,d){var s,r
if(d){s=b.w
if(A.aX(b)||b===t.K)return b
else if(s===1)return A.c0(a,"fq",[b])
else if(b===t.P||b===t.T)return t.bc}r=new A.ac(null,null)
r.w=7
r.x=b
r.as=c
return A.aw(a,r)},
iL(a,b){var s,r,q=""+b+"^",p=a.eC.get(q)
if(p!=null)return p
s=new A.ac(null,null)
s.w=13
s.x=b
s.as=q
r=A.aw(a,s)
a.eC.set(q,r)
return r},
c_(a){var s,r,q,p=a.length
for(s="",r="",q=0;q<p;++q,r=",")s+=r+a[q].as
return s},
iH(a){var s,r,q,p,o,n=a.length
for(s="",r="",q=0;q<n;q+=3,r=","){p=a[q]
o=a[q+1]?"!":":"
s+=r+p+o+a[q+2].as}return s},
c0(a,b,c){var s,r,q,p=b
if(c.length>0)p+="<"+A.c_(c)+">"
s=a.eC.get(p)
if(s!=null)return s
r=new A.ac(null,null)
r.w=8
r.x=b
r.y=c
if(c.length>0)r.c=c[0]
r.as=p
q=A.aw(a,r)
a.eC.set(p,q)
return q},
eZ(a,b,c){var s,r,q,p,o,n
if(b.w===9){s=b.x
r=b.y.concat(c)}else{r=c
s=b}q=s.as+(";<"+A.c_(r)+">")
p=a.eC.get(q)
if(p!=null)return p
o=new A.ac(null,null)
o.w=9
o.x=s
o.y=r
o.as=q
n=A.aw(a,o)
a.eC.set(q,n)
return n},
fQ(a,b,c){var s,r,q="+"+(b+"("+A.c_(c)+")"),p=a.eC.get(q)
if(p!=null)return p
s=new A.ac(null,null)
s.w=10
s.x=b
s.y=c
s.as=q
r=A.aw(a,s)
a.eC.set(q,r)
return r},
fN(a,b,c){var s,r,q,p,o,n=b.as,m=c.a,l=m.length,k=c.b,j=k.length,i=c.c,h=i.length,g="("+A.c_(m)
if(j>0){s=l>0?",":""
g+=s+"["+A.c_(k)+"]"}if(h>0){s=l>0?",":""
g+=s+"{"+A.iH(i)+"}"}r=n+(g+")")
q=a.eC.get(r)
if(q!=null)return q
p=new A.ac(null,null)
p.w=11
p.x=b
p.y=c
p.as=r
o=A.aw(a,p)
a.eC.set(r,o)
return o},
f_(a,b,c,d){var s,r=b.as+("<"+A.c_(c)+">"),q=a.eC.get(r)
if(q!=null)return q
s=A.iJ(a,b,c,r,d)
a.eC.set(r,s)
return s},
iJ(a,b,c,d,e){var s,r,q,p,o,n,m,l
if(e){s=c.length
r=A.dy(s)
for(q=0,p=0;p<s;++p){o=c[p]
if(o.w===1){r[p]=o;++q}}if(q>0){n=A.ax(a,b,r,0)
m=A.bg(a,c,r,0)
return A.f_(a,n,m,c!==m)}}l=new A.ac(null,null)
l.w=12
l.x=b
l.y=c
l.as=d
return A.aw(a,l)},
ix(a,b,c,d){return{u:a,e:b,r:c,s:[],p:0,n:d}},
iD(a){var s,r,q,p,o,n,m,l=a.r,k=a.s
for(s=l.length,r=0;r<s;){q=l.charCodeAt(r)
if(q>=48&&q<=57)r=A.iz(r+1,q,l,k)
else if((((q|32)>>>0)-97&65535)<26||q===95||q===36||q===124)r=A.fK(a,r,l,k,!1)
else if(q===46)r=A.fK(a,r,l,k,!0)
else{++r
switch(q){case 44:break
case 58:k.push(!1)
break
case 33:k.push(!0)
break
case 59:k.push(A.aV(a.u,a.e,k.pop()))
break
case 94:k.push(A.iL(a.u,k.pop()))
break
case 35:k.push(A.c1(a.u,5,"#"))
break
case 64:k.push(A.c1(a.u,2,"@"))
break
case 126:k.push(A.c1(a.u,3,"~"))
break
case 60:k.push(a.p)
a.p=k.length
break
case 62:A.iB(a,k)
break
case 38:A.iA(a,k)
break
case 63:p=a.u
k.push(A.fP(p,A.aV(p,a.e,k.pop()),a.n))
break
case 47:p=a.u
k.push(A.fO(p,A.aV(p,a.e,k.pop()),a.n))
break
case 40:k.push(-3)
k.push(a.p)
a.p=k.length
break
case 41:A.iy(a,k)
break
case 91:k.push(a.p)
a.p=k.length
break
case 93:o=k.splice(a.p)
A.fL(a.u,a.e,o)
a.p=k.pop()
k.push(o)
k.push(-1)
break
case 123:k.push(a.p)
a.p=k.length
break
case 125:o=k.splice(a.p)
A.iE(a.u,a.e,o)
a.p=k.pop()
k.push(o)
k.push(-2)
break
case 43:n=l.indexOf("(",r)
k.push(l.substring(r,n))
k.push(-4)
k.push(a.p)
a.p=k.length
r=n+1
break
default:throw"Bad character "+q}}}m=k.pop()
return A.aV(a.u,a.e,m)},
iz(a,b,c,d){var s,r,q=b-48
for(s=c.length;a<s;++a){r=c.charCodeAt(a)
if(!(r>=48&&r<=57))break
q=q*10+(r-48)}d.push(q)
return a},
fK(a,b,c,d,e){var s,r,q,p,o,n,m=b+1
for(s=c.length;m<s;++m){r=c.charCodeAt(m)
if(r===46){if(e)break
e=!0}else{if(!((((r|32)>>>0)-97&65535)<26||r===95||r===36||r===124))q=r>=48&&r<=57
else q=!0
if(!q)break}}p=c.substring(b,m)
if(e){s=a.u
o=a.e
if(o.w===9)o=o.x
n=A.iP(s,o.x)[p]
if(n==null)A.p('No "'+p+'" in "'+A.iq(o)+'"')
d.push(A.c2(s,o,n))}else d.push(p)
return m},
iB(a,b){var s,r=a.u,q=A.fJ(a,b),p=b.pop()
if(typeof p=="string")b.push(A.c0(r,p,q))
else{s=A.aV(r,a.e,p)
switch(s.w){case 11:b.push(A.f_(r,s,q,a.n))
break
default:b.push(A.eZ(r,s,q))
break}}},
iy(a,b){var s,r,q,p=a.u,o=b.pop(),n=null,m=null
if(typeof o=="number")switch(o){case-1:n=b.pop()
break
case-2:m=b.pop()
break
default:b.push(o)
break}else b.push(o)
s=A.fJ(a,b)
o=b.pop()
switch(o){case-3:o=b.pop()
if(n==null)n=p.sEA
if(m==null)m=p.sEA
r=A.aV(p,a.e,o)
q=new A.cR()
q.a=s
q.b=n
q.c=m
b.push(A.fN(p,r,q))
return
case-4:b.push(A.fQ(p,b.pop(),s))
return
default:throw A.d(A.c9("Unexpected state under `()`: "+A.f(o)))}},
iA(a,b){var s=b.pop()
if(0===s){b.push(A.c1(a.u,1,"0&"))
return}if(1===s){b.push(A.c1(a.u,4,"1&"))
return}throw A.d(A.c9("Unexpected extended operation "+A.f(s)))},
fJ(a,b){var s=b.splice(a.p)
A.fL(a.u,a.e,s)
a.p=b.pop()
return s},
aV(a,b,c){if(typeof c=="string")return A.c0(a,c,a.sEA)
else if(typeof c=="number"){b.toString
return A.iC(a,b,c)}else return c},
fL(a,b,c){var s,r=c.length
for(s=0;s<r;++s)c[s]=A.aV(a,b,c[s])},
iE(a,b,c){var s,r=c.length
for(s=2;s<r;s+=3)c[s]=A.aV(a,b,c[s])},
iC(a,b,c){var s,r,q=b.w
if(q===9){if(c===0)return b.x
s=b.y
r=s.length
if(c<=r)return s[c-1]
c-=r
b=b.x
q=b.w}else if(c===0)return b
if(q!==8)throw A.d(A.c9("Indexed base must be an interface type"))
s=b.y
if(c<=s.length)return s[c-1]
throw A.d(A.c9("Bad index "+c+" for "+b.m(0)))},
he(a,b,c){var s,r=b.d
if(r==null)r=b.d=new Map()
s=r.get(c)
if(s==null){s=A.F(a,b,null,c,null)
r.set(c,s)}return s},
F(a,b,c,d,e){var s,r,q,p,o,n,m,l,k,j,i
if(b===d)return!0
if(A.aX(d))return!0
s=b.w
if(s===4)return!0
if(A.aX(b))return!1
if(b.w===1)return!0
r=s===13
if(r)if(A.F(a,c[b.x],c,d,e))return!0
q=d.w
p=t.P
if(b===p||b===t.T){if(q===7)return A.F(a,b,c,d.x,e)
return d===p||d===t.T||q===6}if(d===t.K){if(s===7)return A.F(a,b.x,c,d,e)
return s!==6}if(s===7){if(!A.F(a,b.x,c,d,e))return!1
return A.F(a,A.eU(a,b),c,d,e)}if(s===6)return A.F(a,p,c,d,e)&&A.F(a,b.x,c,d,e)
if(q===7){if(A.F(a,b,c,d.x,e))return!0
return A.F(a,b,c,A.eU(a,d),e)}if(q===6)return A.F(a,b,c,p,e)||A.F(a,b,c,d.x,e)
if(r)return!1
p=s!==11
if((!p||s===12)&&d===t.Y)return!0
o=s===10
if(o&&d===t.cY)return!0
if(q===12){if(b===t.M)return!0
if(s!==12)return!1
n=b.y
m=d.y
l=n.length
if(l!==m.length)return!1
c=c==null?n:n.concat(c)
e=e==null?m:m.concat(e)
for(k=0;k<l;++k){j=n[k]
i=m[k]
if(!A.F(a,j,c,i,e)||!A.F(a,i,e,j,c))return!1}return A.h2(a,b.x,c,d.x,e)}if(q===11){if(b===t.M)return!0
if(p)return!1
return A.h2(a,b,c,d,e)}if(s===8){if(q!==8)return!1
return A.ji(a,b,c,d,e)}if(o&&q===10)return A.jp(a,b,c,d,e)
return!1},
h2(a3,a4,a5,a6,a7){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c,b,a,a0,a1,a2
if(!A.F(a3,a4.x,a5,a6.x,a7))return!1
s=a4.y
r=a6.y
q=s.a
p=r.a
o=q.length
n=p.length
if(o>n)return!1
m=n-o
l=s.b
k=r.b
j=l.length
i=k.length
if(o+j<n+i)return!1
for(h=0;h<o;++h){g=q[h]
if(!A.F(a3,p[h],a7,g,a5))return!1}for(h=0;h<m;++h){g=l[h]
if(!A.F(a3,p[o+h],a7,g,a5))return!1}for(h=0;h<i;++h){g=l[m+h]
if(!A.F(a3,k[h],a7,g,a5))return!1}f=s.c
e=r.c
d=f.length
c=e.length
for(b=0,a=0;a<c;a+=3){a0=e[a]
for(;;){if(b>=d)return!1
a1=f[b]
b+=3
if(a0<a1)return!1
a2=f[b-2]
if(a1<a0){if(a2)return!1
continue}g=e[a+1]
if(a2&&!g)return!1
g=f[b-1]
if(!A.F(a3,e[a+2],a7,g,a5))return!1
break}}while(b<d){if(f[b+1])return!1
b+=3}return!0},
ji(a,b,c,d,e){var s,r,q,p,o,n=b.x,m=d.x
while(n!==m){s=a.tR[n]
if(s==null)return!1
if(typeof s=="string"){n=s
continue}r=s[m]
if(r==null)return!1
q=r.length
p=q>0?new Array(q):v.typeUniverse.sEA
for(o=0;o<q;++o)p[o]=A.c2(a,b,r[o])
return A.fU(a,p,null,c,d.y,e)}return A.fU(a,b.y,null,c,d.y,e)},
fU(a,b,c,d,e,f){var s,r=b.length
for(s=0;s<r;++s)if(!A.F(a,b[s],d,e[s],f))return!1
return!0},
jp(a,b,c,d,e){var s,r=b.y,q=d.y,p=r.length
if(p!==q.length)return!1
if(b.x!==d.x)return!1
for(s=0;s<p;++s)if(!A.F(a,r[s],c,q[s],e))return!1
return!0},
bk(a){var s=a.w,r=!0
if(!(a===t.P||a===t.T))if(!A.aX(a))if(s!==6)r=s===7&&A.bk(a.x)
return r},
aX(a){var s=a.w
return s===2||s===3||s===4||s===5||a===t.X},
fT(a,b){var s,r,q=Object.keys(b),p=q.length
for(s=0;s<p;++s){r=q[s]
a[r]=b[r]}},
dy(a){return a>0?new Array(a):v.typeUniverse.sEA},
ac:function ac(a,b){var _=this
_.a=a
_.b=b
_.r=_.f=_.d=_.c=null
_.w=0
_.as=_.Q=_.z=_.y=_.x=null},
cR:function cR(){this.c=this.b=this.a=null},
du:function du(a){this.a=a},
cQ:function cQ(){},
bf:function bf(a){this.a=a},
fM(a,b,c){return 0},
bZ:function bZ(a,b){var _=this
_.a=a
_.e=_.d=_.c=_.b=null
_.$ti=b},
be:function be(a,b){this.a=a
this.$ti=b},
i8(a,b){return new A.an(a.h("@<0>").A(b).h("an<1,2>"))},
o(a,b,c){return b.h("@<0>").A(c).h("fu<1,2>").a(A.k6(a,new A.an(b.h("@<0>").A(c).h("an<1,2>"))))},
r(a,b){return new A.an(a.h("@<0>").A(b).h("an<1,2>"))},
fw(a){return new A.ad(a.h("ad<0>"))},
a2(a){return new A.ad(a.h("ad<0>"))},
i9(a,b){return b.h("fv<0>").a(A.k7(a,new A.ad(b.h("ad<0>"))))},
eY(){var s=Object.create(null)
s["<non-identifier-key>"]=s
delete s["<non-identifier-key>"]
return s},
fI(a,b,c){var s=new A.aU(a,b,c.h("aU<0>"))
s.c=a.e
return s},
eI(a,b){var s=J.w(a)
if(s.k())return s.gl()
return null},
eM(a,b,c){var s=A.i8(b,c)
a.L(0,new A.db(s,b,c))
return s},
cE(a,b){var s,r,q=A.fw(b)
for(s=a.length,r=0;r<a.length;a.length===s||(0,A.e)(a),++r)q.j(0,b.a(a[r]))
return q},
ia(a,b){var s=A.fw(b)
s.X(0,a)
return s},
eO(a){var s,r
if(A.fa(a))return"{...}"
s=new A.bb("")
try{r={}
B.a.j($.a4,a)
s.a+="{"
r.a=!0
a.L(0,new A.dd(r,s))
s.a+="}"}finally{if(0>=$.a4.length)return A.b($.a4,-1)
$.a4.pop()}r=s.a
return r.charCodeAt(0)==0?r:r},
ad:function ad(a){var _=this
_.a=0
_.f=_.e=_.d=_.c=_.b=null
_.r=0
_.$ti=a},
cU:function cU(a){this.a=a
this.c=this.b=null},
aU:function aU(a,b,c){var _=this
_.a=a
_.b=b
_.d=_.c=null
_.$ti=c},
db:function db(a,b,c){this.a=a
this.b=b
this.c=c},
L:function L(){},
u:function u(){},
dc:function dc(a){this.a=a},
dd:function dd(a,b){this.a=a
this.b=b},
at:function at(){},
bY:function bY(){},
jz(a,b){var s,r,q,p=null
try{p=JSON.parse(a)}catch(r){s=A.bm(r)
q=A.D(String(s),null)
throw A.d(q)}q=A.dD(p)
return q},
dD(a){var s
if(a==null)return null
if(typeof a!="object")return a
if(!Array.isArray(a))return new A.cS(a,Object.create(null))
for(s=0;s<a.length;++s)a[s]=A.dD(a[s])
return a},
ft(a,b,c){return new A.bz(a,b)},
j1(a){return a.t()},
iv(a,b){return new A.dp(a,[],A.jP())},
iw(a,b,c){var s,r=new A.bb(""),q=A.iv(r,b)
q.a9(a)
s=r.a
return s.charCodeAt(0)==0?s:s},
cS:function cS(a,b){this.a=a
this.b=b
this.c=null},
cT:function cT(a){this.a=a},
cc:function cc(){},
b1:function b1(){},
bz:function bz(a,b){this.a=a
this.b=b},
cA:function cA(a,b){this.a=a
this.b=b},
cz:function cz(){},
cC:function cC(a){this.b=a},
cB:function cB(a){this.a=a},
dq:function dq(){},
dr:function dr(a,b){this.a=a
this.b=b},
dp:function dp(a,b,c){this.c=a
this.a=b
this.b=c},
cP:function cP(){},
dx:function dx(a){this.b=0
this.c=a},
bj(a){var s=A.il(a,null)
if(s!=null)return s
throw A.d(A.D(a,null))},
eN(a,b,c,d){var s,r=J.i2(a,d)
if(a!==0&&b!=null)for(s=0;s<a;++s)r[s]=b
return r},
ib(a,b,c){var s,r,q=A.c([],c.h("m<0>"))
for(s=a.length,r=0;r<a.length;a.length===s||(0,A.e)(a),++r)B.a.j(q,c.a(a[r]))
q.$flags=1
return q},
W(a,b){var s,r
if(Array.isArray(a))return A.c(a.slice(0),b.h("m<0>"))
s=A.c([],b.h("m<0>"))
for(r=J.w(a);r.k();)B.a.j(s,r.gl())
return s},
is(a){var s
A.eT(0,"start")
s=A.it(a,0,null)
return s},
it(a,b,c){var s=a.length
if(b>=s)return""
return A.im(a,b,s)},
fC(a){return new A.cx(a,A.i7(a,!1,!0,!1,!1,""))},
fE(a,b,c){var s=J.w(b)
if(!s.k())return a
if(c.length===0){do a+=A.f(s.gl())
while(s.k())}else{a+=A.f(s.gl())
while(s.k())a=a+c+A.f(s.gl())}return a},
hS(a,b,c,d,e,f,g,h,i){var s="microsecond",r=A.fA(a,b,c,d,e,f,g,h,i)
if(r==null)return null
if(h>999)A.p(A.a7(h,0,999,s,null))
if(r<-864e13||r>864e13)A.p(A.a7(r,-864e13,864e13,"millisecondsSinceEpoch",null))
if(r===864e13&&h!==0)A.p(A.hI(h,s,"Time including microseconds is outside valid range"))
A.jL(i,"isUtc",t.y)
return new A.ar(r,h,i)},
hR(a,b,c){var s=A.fA(a,b,c,0,0,0,0,0,!1)
return new A.ar(s==null?new A.d4(a,b,c,0,0,0,0,0).$0():s,0,!1)},
hU(a){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c=$.ho().aT(a)
if(c!=null){s=new A.d5()
r=c.b
if(1>=r.length)return A.b(r,1)
q=r[1]
q.toString
p=A.bj(q)
if(2>=r.length)return A.b(r,2)
q=r[2]
q.toString
o=A.bj(q)
if(3>=r.length)return A.b(r,3)
q=r[3]
q.toString
n=A.bj(q)
if(4>=r.length)return A.b(r,4)
m=s.$1(r[4])
if(5>=r.length)return A.b(r,5)
l=s.$1(r[5])
if(6>=r.length)return A.b(r,6)
k=s.$1(r[6])
if(7>=r.length)return A.b(r,7)
j=new A.d6().$1(r[7])
i=B.b.P(j,1000)
q=r.length
if(8>=q)return A.b(r,8)
h=r[8]!=null
if(h){if(9>=q)return A.b(r,9)
g=r[9]
if(g!=null){f=g==="-"?-1:1
if(10>=q)return A.b(r,10)
q=r[10]
q.toString
e=A.bj(q)
if(11>=r.length)return A.b(r,11)
l-=f*(s.$1(r[11])+60*e)}}d=A.hS(p,o,n,m,l,k,i,j%1000,h)
if(d==null)throw A.d(A.D("Time out of range",a))
return d}else throw A.d(A.D("Invalid date format",a))},
hV(a){var s,r
try{s=A.hU(a)
return s}catch(r){if(A.bm(r) instanceof A.G)return null
else throw r}},
hT(a){var s=Math.abs(a),r=a<0?"-":""
if(s>=1000)return""+a
if(s>=100)return r+"0"+s
if(s>=10)return r+"00"+s
return r+"000"+s},
fo(a){if(a>=100)return""+a
if(a>=10)return"0"+a
return"00"+a},
ce(a){if(a>=10)return""+a
return"0"+a},
ch(a){if(typeof a=="number"||A.dH(a)||a==null)return J.b_(a)
if(typeof a=="string")return JSON.stringify(a)
return A.fz(a)},
c9(a){return new A.c8(a)},
d1(a){return new A.af(!1,null,null,a)},
hI(a,b,c){return new A.af(!0,a,b,c)},
io(a,b){return new A.bK(null,null,!0,a,b,"Value not in range")},
a7(a,b,c,d,e){return new A.bK(b,c,!0,a,d,"Invalid value")},
fB(a,b,c){if(0>a||a>c)throw A.d(A.a7(a,0,c,"start",null))
if(b!=null){if(a>b||b>c)throw A.d(A.a7(b,a,c,"end",null))
return b}return c},
eT(a,b){if(a<0)throw A.d(A.a7(a,0,null,b,null))
return a},
eH(a,b,c,d){return new A.cr(b,!0,a,d,"Index out of range")},
dk(a){return new A.bP(a)},
fG(a){return new A.cN(a)},
eV(a){return new A.ba(a)},
O(a){return new A.cd(a)},
D(a,b){return new A.G(a,b)},
i1(a,b,c){var s,r
if(A.fa(a)){if(b==="("&&c===")")return"(...)"
return b+"..."+c}s=A.c([],t.s)
B.a.j($.a4,a)
try{A.jt(a,s)}finally{if(0>=$.a4.length)return A.b($.a4,-1)
$.a4.pop()}r=A.fE(b,t.r.a(s),", ")+c
return r.charCodeAt(0)==0?r:r},
eJ(a,b,c){var s,r
if(A.fa(a))return b+"..."+c
s=new A.bb(b)
B.a.j($.a4,a)
try{r=s
r.a=A.fE(r.a,a,", ")}finally{if(0>=$.a4.length)return A.b($.a4,-1)
$.a4.pop()}s.a+=c
r=s.a
return r.charCodeAt(0)==0?r:r},
jt(a,b){var s,r,q,p,o,n,m,l=a.gq(a),k=0,j=0
for(;;){if(!(k<80||j<3))break
if(!l.k())return
s=A.f(l.gl())
B.a.j(b,s)
k+=s.length+2;++j}if(!l.k()){if(j<=5)return
if(0>=b.length)return A.b(b,-1)
r=b.pop()
if(0>=b.length)return A.b(b,-1)
q=b.pop()}else{p=l.gl();++j
if(!l.k()){if(j<=4){B.a.j(b,A.f(p))
return}r=A.f(p)
if(0>=b.length)return A.b(b,-1)
q=b.pop()
k+=r.length+2}else{o=l.gl();++j
for(;l.k();p=o,o=n){n=l.gl();++j
if(j>100){for(;;){if(!(k>75&&j>3))break
if(0>=b.length)return A.b(b,-1)
k-=b.pop().length+2;--j}B.a.j(b,"...")
return}}q=A.f(p)
r=A.f(o)
k+=r.length+q.length+4}}if(j>b.length+2){k+=5
m="..."}else m=null
for(;;){if(!(k>80&&b.length>3))break
if(0>=b.length)return A.b(b,-1)
k-=b.pop().length+2
if(m==null){k+=5
m="..."}}if(m!=null)B.a.j(b,m)
B.a.j(b,q)
B.a.j(b,r)},
fx(a,b,c,d,e){return new A.aE(a,b.h("@<0>").A(c).A(d).A(e).h("aE<1,2,3,4>"))},
aP(a,b,c,d){var s
if(B.d===c){s=J.a1(a)
b=J.a1(b)
return A.dh(A.ao(A.ao($.d_(),s),b))}if(B.d===d){s=J.a1(a)
b=J.a1(b)
c=J.a1(c)
return A.dh(A.ao(A.ao(A.ao($.d_(),s),b),c))}s=J.a1(a)
b=J.a1(b)
c=J.a1(c)
d=J.a1(d)
d=A.dh(A.ao(A.ao(A.ao(A.ao($.d_(),s),b),c),d))
return d},
eP(a){var s,r,q=$.d_()
for(s=a.length,r=0;r<a.length;a.length===s||(0,A.e)(a),++r)q=A.ao(q,J.a1(a[r]))
return A.dh(q)},
d4:function d4(a,b,c,d,e,f,g,h){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e
_.f=f
_.r=g
_.w=h},
ar:function ar(a,b,c){this.a=a
this.b=b
this.c=c},
d5:function d5(){},
d6:function d6(){},
dl:function dl(){},
v:function v(){},
c8:function c8(a){this.a=a},
bO:function bO(){},
af:function af(a,b,c,d){var _=this
_.a=a
_.b=b
_.c=c
_.d=d},
bK:function bK(a,b,c,d,e,f){var _=this
_.e=a
_.f=b
_.a=c
_.b=d
_.c=e
_.d=f},
cr:function cr(a,b,c,d,e){var _=this
_.f=a
_.a=b
_.b=c
_.c=d
_.d=e},
bP:function bP(a){this.a=a},
cN:function cN(a){this.a=a},
ba:function ba(a){this.a=a},
cd:function cd(a){this.a=a},
cG:function cG(){},
bN:function bN(){},
dm:function dm(a){this.a=a},
G:function G(a,b){this.a=a
this.b=b},
h:function h(){},
A:function A(a,b,c){this.a=a
this.b=b
this.$ti=c},
bI:function bI(){},
k:function k(){},
bb:function bb(a){this.a=a},
cg:function cg(){},
hW(a,b){var s,r,q,p,o,n,m,l,k,j=null,i="holds_minutes",h=A.a5(a,b),g=A.T(h,"kind",b),f=A.T(h,"place",b),e=A.T(h,"id",b),d=A.T(h,"label",b)
A:{if("hands"===g){s=B.h
break A}if("passive"===g){s=B.n
break A}s=A.p(A.D(b+u.a+g+'"',j))}r=A.bl(h,"minutes_low",b)
q=A.bl(h,"minutes_high",b)
B:{if("oven"===f){p=B.i
break B}if("hob"===f){p=B.a_
break B}if("none"===f){p=B.k
break B}p=A.p(A.D(b+'.place: expected "oven", "hob" or "none", got "'+f+'"',j))}o=A.hk(h,"temp_c",b)
n=h.i(0,"after")==null?B.o:A.c6(h,"after",b)
m=A.c6(h,"sources",b)
l=h.i(0,i)==null?j:A.bl(h,i,b)
k=A.hj(h,"prep",b)
return new A.cj(e,d,s,r,q,p,o,n,m,l,k,h.i(0,"timer")==null?j:A.d8(h.i(0,"timer"),b+".timer"))},
eE(a,b){var s,r,q,p,o,n=A.a5(a,b),m=A.T(n,"dish",b),l=A.c([],t.cK)
for(s=A.ab(A.c5(n,"tasks",b),0,t.X),r=J.w(s.a),q=s.b,s=new A.q(r,q,A.j(s).h("q<1>")),p=b+".tasks[";s.k();){o=s.c
o=o>=0?new A.E(q+o,r.gl()):A.p(A.Q())
l.push(A.hW(o.b,p+o.a+"]"))}return new A.ci(m,l)},
jT(a,b,c){var s,r,q,p,o,n,m,l,k,j,i,h=A.c([],t.s),g=a.a
if(g!==b)B.a.j(h,'It is for the dish "'+g+'", not "'+b+'".')
g=a.b
if(g.length===0)B.a.j(h,"It has no tasks.")
s=t.N
r=A.a2(s)
for(q=g.length,p=0;o=g.length,p<o;g.length===q||(0,A.e)(g),++p){o=g[p].a
if(!r.j(0,o))B.a.j(h,'Two tasks are called "'+o+'".')}n=A.a2(s)
for(p=0;p<g.length;g.length===o||(0,A.e)(g),++p){m=g[p]
s=m.x
n.X(0,s)
if(s.length===0)B.a.j(h,'"'+m.b+'" cites no recipe work.')
s=m.e
q=m.d
if(s<q)B.a.j(h,'"'+m.b+'" takes '+q+" to "+s+" minutes.")
for(s=m.w,q=s.length,l='"'+m.b+'" waits on "',k=0;k<s.length;s.length===q||(0,A.e)(s),++k){j=s[k]
if(!r.B(0,j))B.a.j(h,l+j+'", which is no task.')}}for(g=c.length,p=0;p<c.length;c.length===g||(0,A.e)(c),++p){i=c[p]
if(!n.B(0,i))B.a.j(h,"No task covers "+i+".")}return h},
bu:function bu(a,b){this.a=a
this.b=b},
cj:function cj(a,b,c,d,e,f,g,h,i,j,k,l){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e
_.f=f
_.r=g
_.w=h
_.x=i
_.y=j
_.z=k
_.Q=l},
ci:function ci(a,b){this.a=a
this.b=b},
f1(a){var s,r,q,p,o,n
A:{if(t.G.b(a)){s=t.N
r=A.r(s,t.X)
for(s=a.gG().S(0,new A.dB(),s).aY(0),B.a.J(s),q=s.length,p=0;p<s.length;s.length===q||(0,A.e)(s),++p){o=s[p]
r.n(0,o,A.f1(a.i(0,o)))}s=r
break A}if(t.j.b(a)){s=[]
for(r=J.w(a);r.k();)s.push(A.f1(r.gl()))
break A}s=!1
if(typeof a=="number"){if(isFinite(a))s=a===(a<0?Math.ceil(a):Math.floor(a))
n=a}else n=null
if(s){s=J.fg(n)
break A}s=a
break A}return s},
dB:function dB(){},
h9(e7,e8){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c,b,a,a0,a1,a2,a3,a4,a5,a6,a7,a8,a9,b0,b1,b2,b3,b4,b5,b6,b7,b8,b9,c0,c1,c2,c3,c4,c5,c6,c7,c8,c9,d0,d1,d2,d3,d4,d5,d6,d7,d8,d9,e0=null,e1=t.cv,e2=A.c([],e1),e3=e8.a,e4=t.N,e5=t.I,e6=A.r(e4,e5)
for(s=e3.length,r=0;q=e3.length,r<q;e3.length===s||(0,A.e)(e3),++r){p=e3[r]
e6.aw(p.a,new A.dP(p))}o=new A.dX(e7)
n=new A.dO()
m=A.a2(e4)
for(s=t.s,r=0;l=e3.length,r<l;e3.length===q||(0,A.e)(e3),++r){l=e3[r].a
if(!m.j(0,l))B.a.j(e2,new A.n(B.y,'Two tasks share the id "'+l+'". Every task needs its own.',A.c([l],s)))}for(r=0;r<e3.length;e3.length===l||(0,A.e)(e3),++r){p=e3[r]
q=p.b
if(e7.ao(q)==null)B.a.j(e2,new A.n(B.z,'"'+p.c+'" belongs to dish "'+q+'", which is not on the menu.',A.c([p.a],s)))}for(q=e7.d,l=q.length,r=0;r<q.length;q.length===l||(0,A.e)(q),++r){k=q[r]
if(!B.a.U(e3,new A.dQ(k)))B.a.j(e2,new A.n(B.I,k.b+" has no tasks. Every dish on the menu needs a way to the table.",B.o))}for(l=e3.length,r=0;r<e3.length;e3.length===l||(0,A.e)(e3),++r){p=e3[r]
for(j=p.w,i=j.length,h=p.a,g=0;g<j.length;j.length===i||(0,A.e)(j),++g){f=j[g]
if(f===h)B.a.j(e2,new A.n(B.r,A.f(o.$1(p))+" waits on itself.",A.c([h],s)))
else if(!e6.F(f))B.a.j(e2,new A.n(B.r,A.f(o.$1(p))+' waits on "'+f+'", which is not a task in the plan.',A.c([h],s)))}}e=A.j3(e3,e6)
if(e!=null){l=A.B(e)
B.a.j(e2,new A.n(B.J,"These tasks wait on each other in a circle: "+new A.M(e,l.h("i(1)").a(new A.dR(o,e6)),l.h("M<1,i>")).V(0," \u2192 ")+".",e))}for(l=e3.length,j=e7.b,i=j.b,h=i,r=0;d=e3.length,r<d;e3.length===l||(0,A.e)(e3),++r){p=e3[r]
c=p.r
d=c instanceof A.H
if(d){b=c.a
a=c.b}else{a=e0
b=a}if(d){a0=j.av(b)
if(a0==null)B.a.j(e2,new A.n(B.m,A.f(o.$1(p))+' uses oven "'+A.f(b)+'", which this kitchen does not have.',A.c([p.a],s)))
else{d=a0.c
if(typeof a!=="number")return a.aB()
if(a>d)B.a.j(e2,new A.n(B.m,A.f(o.$1(p))+" uses shelf "+a+" of "+a0.b+", which has "+d+".",A.c([p.a],s)))}continue}d=c instanceof A.a6
a1=d?c.a:e0
if(d){if(typeof a1!=="number")return a1.aB()
if(a1>i)B.a.j(e2,new A.n(B.m,A.f(o.$1(p))+" uses hob ring "+a1+". This kitchen has "+h+".",A.c([p.a],s)))
continue}if(c==null)continue}for(r=0;l=e3.length,r<l;e3.length===d||(0,A.e)(e3),++r){p=e3[r]
if(p.e<0)B.a.j(e2,new A.n(B.K,A.f(o.$1(p))+" starts before the day begins. Everything is cooked on the day.",A.c([p.a],s)))}for(i=e7.a,r=0;h=e3.length,r<h;e3.length===l||(0,A.e)(e3),++r){p=e3[r]
h=p.e
d=h+p.f
if(d>i)B.a.j(e2,new A.n(B.L,A.f(o.$1(p))+" runs "+A.f(n.$1(h))+"\u2013"+A.f(n.$1(d))+", past serving at "+A.f(n.$1(i))+".",A.c([p.a],s)))}for(r=0;l=e3.length,r<l;e3.length===h||(0,A.e)(e3),++r){p=e3[r]
for(l=p.w,d=l.length,a2=p.e,a3=p.a,g=0;g<l.length;l.length===d||(0,A.e)(l),++g){f=e6.i(0,l[g])
if(f==null||f.a===a3)continue
a4=f.e+f.f
if(a2<a4)B.a.j(e2,new A.n(B.M,A.f(o.$1(p))+" starts at "+A.f(n.$1(a2))+", but "+A.f(o.$1(f))+" only finishes at "+A.f(n.$1(a4))+".",A.c([f.a,a3],s)))}}a5=A.r(e4,t.aG)
for(h=t.w,r=0;d=e3.length,r<d;e3.length===l||(0,A.e)(e3),++r){p=e3[r]
for(d=p.w,a2=d.length,g=0;g<d.length;d.length===a2||(0,A.e)(d),++g){a6=d[g]
a3=a5.i(0,a6)
if(a3==null){a3=A.c([],h)
a5.n(0,a6,a3)}B.a.j(a3,p)}}l=A.r(e4,t.cg)
for(r=0;a2=e3.length,r<a2;e3.length===d||(0,A.e)(e3),++r){p=e3[r]
l.n(0,p.a,A.ja(p,e7))}for(r=0;d=e3.length,r<d;e3.length===a2||(0,A.e)(e3),++r){p=e3[r]
d=p.a
a7=l.i(0,d)
if(a7==null)continue
a8=p.x
a3=a8==null
if(!a3&&a8<=a7.b)continue
e8=a3?"waits as long as it likes":"holds "+A.f(a8)+" min"
a3=a7.a
a4=""+a7.b
a9=a3?"its recipe gives it "+a4+" min":"the recipe tasks it covers hold at most "+a4+" min"
B.a.j(e2,new A.n(B.N,A.f(o.$1(p))+" "+e8+" in the plan, but "+a9+". A plan may shorten a hold, never lengthen it.",A.c([d],s)))}for(r=0;r<e3.length;e3.length===d||(0,A.e)(e3),++r){p=e3[r]
a2=p.a
a3=l.i(0,a2)
a7=a3==null?e0:a3.b
a8=p.x
if(a8==null)b0=a7
else b0=a7==null||a8<=a7?a8:a7
if(b0==null)continue
b1=a5.i(0,a2)
if(b1==null||b1.length===0){a3=p.e+p.f
b2=i-a3
if(b2>b0)B.a.j(e2,new A.n(B.l,A.f(o.$1(p))+" is done at "+A.f(n.$1(a3))+" and waits "+b2+" min for the table at "+A.f(n.$1(i))+". It holds "+A.f(b0)+".",A.c([a2],s)))}else for(a3=b1.length,a4=p.e+p.f,b3=A.f(b0),g=0;g<b1.length;b1.length===a3||(0,A.e)(b1),++g){b4=b1[g]
b5=b4.e
b2=b5-a4
if(b2>b0)B.a.j(e2,new A.n(B.l,A.f(o.$1(p))+" is done at "+A.f(n.$1(a4))+" and waits "+b2+" min for "+A.f(o.$1(b4))+" at "+A.f(n.$1(b5))+". It holds "+b3+".",A.c([a2,b4.a],s)))}}for(l=q.length,r=0;r<q.length;q.length===l||(0,A.e)(q),++r){k=q[r]
for(d=e3.length,a2=k.a,b6=e0,g=0;g<e3.length;e3.length===d||(0,A.e)(e3),++g){p=e3[g]
if(p.b===a2)a3=!(p.r!=null&&!p.gaV())
else a3=!0
if(a3)continue
if(b6==null||p.e+p.f>b6.e+b6.f)b6=p}if(b6==null)continue
b7=A.iQ(b6,a5)
d=b6.e+b6.f
a2=i-d
if(a2-b7<=0)continue
b8=b7===0?"":", and what follows it in the dish takes "+b7+" min"
B.a.j(e2,new A.n(B.A,A.f(o.$1(b6))+" comes off the heat at "+A.f(n.$1(d))+", "+a2+" min before serving at "+A.f(n.$1(i))+b8+". Every hot dish comes off the heat at serving, after only its own rest and finishing.",A.c([b6.a],s)))}b9=A.j4(e3)
if(b9!=null)for(q=e3.length,l=b9.a,i=b9.e,r=0;r<e3.length;e3.length===q||(0,A.e)(e3),++r){p=e3[r]
d=p.e
a2=d+p.f
if(a2<=i||!A.j9(p,e6,e7))continue
a3=A.f(o.$1(p))
d=A.f(n.$1(d))
a2=A.f(n.$1(a2))
a4=A.f(o.$1(b9))
b3=A.f(n.$1(i))
b5=p.a
b5=B.a.a1(e3,p)<B.a.a1(e3,b9)?A.c([b5,l],s):A.c([l,b5],s)
B.a.j(e2,new A.n(B.B,a3+" runs "+d+"\u2013"+a2+", but "+a4+" puts the heat on at "+b3+", and all dry prep is done before the heat goes on.",b5))}for(c0=0;q=e3.length,c0<q;c0=c2){c1=e3[c0]
for(c2=c0+1,c3=c1.r,q=c1.e,l=q+c1.f,i=c1.a,d=c3 instanceof A.H,c4=c2;c4<e3.length;++c4){c5=e3[c4]
a2=c5.e
if(!(q<a2+c5.f&&a2<l))continue
c6=n.$1(q>a2?q:a2)
c7=c5.r
if(d&&c7 instanceof A.H&&c3.a===c7.a&&c3.c!==c7.c){a0=c3.a
a2=j.av(a0)
c8=a2==null?e0:a2.b
a0=c8==null?a0:c8
a2=a0.length
if(a2===0)a2=a0
else{if(0>=a2)return A.b(a0,0)
a2=a0[0].toUpperCase()+B.c.aD(a0,1)}B.a.j(e2,new A.n(B.C,a2+" is at "+c3.c+"\xb0C for "+A.f(o.$1(c1))+" and "+c7.c+"\xb0C for "+A.f(o.$1(c5))+" at "+c6+". An oven has one temperature.",A.c([i,c5.a],s)))}}}for(c0=0;c0<q;q=d,c0=c2){if(!(c0<q))return A.b(e3,c0)
c1=e3[c0]
for(c2=c0+1,q=c1.r,l=c1.e,j=l+c1.f,i=c1.a,c4=c2;d=e3.length,c4<d;++c4){c5=e3[c4]
d=c5.e
if(!(l<d+c5.f&&d<j))continue
c6=n.$1(l>d?l:d)
c9=A.jD(q,c5.r,e7)
if(c9!=null)B.a.j(e2,new A.n(B.D,A.f(o.$1(c1))+" and "+A.f(o.$1(c5))+" both need "+c9+" at "+c6+".",A.c([i,c5.a],s)))}}q=A.c([],h)
for(l=e3.length,r=0;r<e3.length;e3.length===l||(0,A.e)(e3),++r){p=e3[r]
if(p.d===B.h&&p.f>0)q.push(p)}l=t.S
j=A.a2(l)
for(i=q.length,r=0;r<q.length;q.length===i||(0,A.e)(q),++r)j.j(0,q[r].e)
d0=A.W(j,j.$ti.c)
B.a.J(d0)
for(j=d0.length,i=e7.c,d1="there are "+i+" cooks",d=i===1,r=0;r<d0.length;d0.length===j||(0,A.e)(d0),++r){d2=d0[r]
a2=A.c([],h)
for(a3=q.length,g=0;g<q.length;q.length===a3||(0,A.e)(q),++g){p=q[g]
a4=p.e
if(a4<=d2&&d2<a4+p.f)a2.push(p)}if(a2.length<=i)continue
d3=d?"there is 1 cook":d1
a3=A.c([],s)
for(a4=a2.length,g=0;g<a2.length;a2.length===a4||(0,A.e)(a2),++g)a3.push(o.$1(a2[g]))
a4=a3.length
a3=a4===1?B.a.gY(a3):B.a.V(B.a.aa(a3,0,a4-1),", ")+" and "+B.a.gaW(a3)
a4=a2.length===2?"both":"all"
b3=A.f(n.$1(d2))
b5=A.c([],s)
for(d4=a2.length,g=0;g<a2.length;a2.length===d4||(0,A.e)(a2),++g)b5.push(a2[g].a)
B.a.j(e2,new A.n(B.E,a3+" "+a4+" need hands at "+b3+", but "+d3+".",b5))}for(q=e3.length,r=0;j=e3.length,r<j;e3.length===q||(0,A.e)(e3),++r){p=e3[r]
j=p.y
if(j.gu(j))B.a.j(e2,new A.n(B.F,A.f(o.$1(p))+" cites no recipe work: give it the step, timer or line it comes from.",A.c([p.a],s)))}q=A.a2(e4)
for(r=0;r<e3.length;e3.length===j||(0,A.e)(e3),++r)for(i=e3[r].y,i=i.gq(i);i.k();)q.j(0,A.C(i.gl()))
q=e7.e.aS(q)
d5=A.W(q,A.j(q).c)
B.a.J(d5)
for(q=d5.length,r=0;r<d5.length;d5.length===q||(0,A.e)(d5),++r)B.a.j(e2,new A.n(B.G,"No task covers "+d5[r]+". Every step, timer and prepared line needs one.",B.o))
q=e7.f
j=q.gG()
j=A.W(j,A.j(j).h("h.E"))
B.a.J(j)
i=j.length
r=0
for(;r<j.length;j.length===i||(0,A.e)(j),++r){d6=j[r]
d7="timer:"+d6
d=A.c([],h)
for(a2=e3.length,g=0;g<e3.length;e3.length===a2||(0,A.e)(e3),++g){p=e3[g]
if(p.y.B(0,d7))d.push(p)}if(d.length===0)continue
if(B.a.U(d,new A.dS(e7)))continue
d8=q.i(0,d6).a
a8=A.jw(d)
if(a8*60>=d8)continue
a2=A.c([],s)
for(a3=d.length,g=0;a4=d.length,g<a4;d.length===a3||(0,A.e)(d),++g)a2.push(d[g].a)
a3=""+a8
if(a4===1){d=A.f(o.$1(B.a.gY(d)))
a4=B.b.a4(d8,60)===0?""+B.b.P(d8,60)+" min":""+d8+" s"
a4=d+" runs "+a3+" min, but the recipe gives "+d7+" at least "+a4+"."
d=a4}else{d=A.jy(d,e7)
a4=B.b.a4(d8,60)===0?""+B.b.P(d8,60)+" min":""+d8+" s"
a4=d+" run "+d7+" for "+a3+" min between them, but the recipe gives it at least "+a4+"."
d=a4}B.a.j(e2,new A.n(B.H,d,a2))}e4=A.r(e4,l)
for(e5=A.ab(e3,0,e5),s=J.w(e5.a),q=e5.b,e5=new A.q(s,q,A.j(e5).h("q<1>"));e5.k();){l=e5.c
l=l>=0?new A.E(q+l,s.gl()):A.p(A.Q())
e4.n(0,l.b.a,l.a)}e5=A.ab(e2,0,t.z)
d9=A.W(e5,A.j(e5).h("h.E"))
B.a.M(d9,new A.dT(new A.dU(e4)))
e1=A.c([],e1)
for(e4=d9.length,r=0;r<d9.length;d9.length===e4||(0,A.e)(d9),++r)e1.push(d9[r].b)
return e1},
iQ(a,b){var s=t.N
return new A.dz(A.r(s,t.S),A.a2(s),b,a).$1(a)},
ha(b3,b4,b5){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c,b,a,a0,a1,a2,a3,a4,a5,a6,a7,a8,a9,b0=t.N,b1=t.I,b2=A.r(b0,b1)
for(s=b4.a,r=s.length,q=0;q<s.length;s.length===r||(0,A.e)(s),++q){p=s[q]
b2.aw(p.a,new A.e5(p))}o=A.c([],t.cb)
for(r=A.ab(b5,0,t.z),n=J.w(r.a),m=r.b,r=new A.q(n,m,A.j(r).h("q<1>")),l=t.d2,k=t.q,j=t.w,i=b3.a;r.k();){h=r.c
h=h>=0?new A.E(m+h,n.gl()):A.p(A.Q())
g=h.b
f=A.c([],j)
for(e=g.c,d=e.length,q=0;q<e.length;e.length===d||(0,A.e)(e),++q){c=b2.i(0,e[q])
if(c!=null)f.push(c)}if(f.length===0)continue
e=g.a
b=A.j0(e,B.a.gap(f).r)
if(b==null)continue
if(e===B.l){e=B.a.gap(f)
a=e.e+e.f
a0=f.length>1?f[1].e:i}else{a=new A.M(f,l.a(new A.e6()),k).T(0,new A.e7())
a0=new A.M(f,l.a(new A.e8()),k).T(0,new A.e9())}B.a.j(o,new A.bX([a,h.a,b,a0]))}r=t.t
n=A.c([],r)
for(a1=0;m=o.length,a1<m;++a1)n.push(a1)
a2=new A.ed(n)
a3=new A.ec(a2,n)
a4=new A.ee(b5,o)
for(n=m,a5=0;a5<n;a5=a6)for(a6=a5+1,a7=a6;n=o.length,a7<n;++a7){if(!(a5<n))return A.b(o,a5)
n=o[a5].a
m=o[a7].a
a8=n[0]<=m[3]&&m[0]<=n[3]
if(n[2]===m[2]&&a8||a4.$1(a5).by(a4.$1(a7)).a!==0)a3.$2(a5,a7)}n=t.S
a9=A.r(n,t.L)
for(a1=0;a1<o.length;++a1){m=a2.$1(a1)
l=a9.i(0,m)
if(l==null){l=A.c([],r)
a9.n(0,m,l)
m=l}else m=l
B.a.j(m,a1)}b0=A.r(b0,n)
for(b1=A.ab(s,0,b1),s=J.w(b1.a),r=b1.b,b1=new A.q(s,r,A.j(b1).h("q<1>"));b1.k();){n=b1.c
n=n>=0?new A.E(r+n,s.gl()):A.p(A.Q())
b0.n(0,n.b.a,n.a)}b1=A.c([],t.E)
for(s=new A.aL(a9,a9.r,a9.e,a9.$ti.h("aL<2>"));s.k();)b1.push(new A.ea(s.d,o,b5,b0).$0())
B.a.M(b1,new A.eb())
return b1},
j0(a,b){var s
A:{s=null
if(B.C===a||B.D===a){B:{if(b instanceof A.H){s="oven:"+b.a
break B}s="hob"
break B}break A}if(B.E===a){s="hands"
break A}if(B.l===a){s="timing"
break A}if(B.y===a||B.z===a||B.I===a||B.r===a||B.J===a||B.m===a||B.K===a||B.L===a||B.M===a||B.N===a||B.A===a||B.B===a||B.F===a||B.G===a||B.H===a)break A}return s},
j4(a){var s,r,q,p
for(s=a.length,r=null,q=0;q<a.length;a.length===s||(0,A.e)(a),++q){p=a[q]
if(!(p.r!=null&&!p.gaV()))continue
if(r==null||p.e<r.e)r=p}return r},
j9(a,b,c){var s,r,q,p=new A.dG(c)
if(!p.$1(a))return!1
s=t.N
r=A.i9([a.a],s)
s=A.W(a.w,s)
while(s.length!==0){if(0<0||0>=s.length)return A.b(s,-1)
q=b.i(0,s.pop())
if(q==null||!r.j(0,q.a))continue
if(!p.$1(q))return!1
B.a.X(s,q.w)}return!0},
jn(a,b){var s,r=a.y
if(r.gC(r)&&r.a0(0,new A.dJ(b)))return!0
s=A.f0(a,b).b
return s.length!==0&&B.a.a0(s,new A.dK())},
f0(a,b){var s,r,q,p,o=b.r,n=o.i(0,a.a)
if(n!=null)return new A.bd(!0,A.c([n],t.V))
s=A.c([],t.V)
for(o=o.gb_(),o=o.gq(o),r=a.y;o.k();){q=o.gl()
p=q.b
if(p.gC(p)&&r.bp(p))s.push(q)}return new A.bd(!1,s)},
jx(a,b){var s,r,q,p,o,n,m=a.r
if(!(m instanceof A.H))return!1
s=m.c
r=A.a2(t.S)
for(q=A.f0(a,b).b,p=q.length,o=0;o<q.length;q.length===p||(0,A.e)(q),++o){n=q[o].d
if(n!=null)r.j(0,n)}return r.a!==0&&!r.B(0,s)},
ja(a,b){var s,r,q,p,o=A.f0(a,b),n=o.b
for(s=n.length,r=null,q=0;q<s;++q){p=n[q].a
if(p==null)return null
if(r==null||p>r)r=p}return r==null?null:new A.bW(o.a,r)},
jw(a){var s,r,q,p,o,n,m,l,k,j=A.c([],t.ao)
for(s=a.length,r=0;r<a.length;a.length===s||(0,A.e)(a),++r){q=a[r]
p=q.e
j.push(new A.E(p,p+q.f))}B.a.M(j,new A.dM())
for(s=j.length,o=0,n=null,m=null,r=0;r<s;++r){p=j[r]
l=p.a
k=p.b
if(m==null||l>m){if(n!=null){m.toString
o+=m-n}m=k
n=l}else if(k>m)m=k}if(n!=null){m.toString
o+=m-n}return o},
jy(a,b){var s,r,q,p,o,n=A.c([],t.s)
for(s=a.length,r=0;r<a.length;a.length===s||(0,A.e)(a),++r)n.push('"'+a[r].c+'"')
q=A.ju(n)
n=A.a2(t.N)
for(s=a.length,r=0;r<a.length;a.length===s||(0,A.e)(a),++r){p=a[r].b
o=b.ao(p)
o=o==null?null:o.b
n.j(0,o==null?p:o)}return q+" ("+n.V(0,", ")+")"},
ju(a){var s=a.length
return s===1?B.a.gY(a):B.a.V(B.a.aa(a,0,s-1),", ")+" and "+B.a.gaW(a)},
jD(a,b,c){var s,r,q
if(a instanceof A.H&&b instanceof A.H&&a.a===b.a&&a.b===b.b){s=a.a
r=c.b.av(s)
q=r==null?null:r.b
s=q==null?s:q
return"shelf "+a.b+" of "+s}if(a instanceof A.a6&&b instanceof A.a6&&a.a===b.a)return"hob ring "+a.a
return null},
j3(a,b){var s,r,q,p,o=A.r(t.N,t.S),n=new A.dF(o,A.c([],t.s),b)
for(s=a.length,r=0;r<a.length;a.length===s||(0,A.e)(a),++r){q=a[r].a
if(o.i(0,q)==null){p=n.$1(q)
if(p!=null)return p}}return null},
z:function z(a,b){this.a=a
this.b=b},
n:function n(a,b,c){this.a=a
this.b=b
this.c=c},
dP:function dP(a){this.a=a},
dX:function dX(a){this.a=a},
dO:function dO(){},
dQ:function dQ(a){this.a=a},
dR:function dR(a,b){this.a=a
this.b=b},
dS:function dS(a){this.a=a},
dU:function dU(a){this.a=a},
dV:function dV(a){this.a=a},
dW:function dW(){},
dT:function dT(a){this.a=a},
dz:function dz(a,b,c,d){var _=this
_.a=a
_.b=b
_.c=c
_.d=d},
dA:function dA(){},
aa:function aa(a,b,c,d,e){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e},
e5:function e5(a){this.a=a},
e6:function e6(){},
e7:function e7(){},
e8:function e8(){},
e9:function e9(){},
ed:function ed(a){this.a=a},
ec:function ec(a,b){this.a=a
this.b=b},
ee:function ee(a,b){this.a=a
this.b=b},
ea:function ea(a,b,c,d){var _=this
_.a=a
_.b=b
_.c=c
_.d=d},
e0:function e0(a){this.a=a},
e1:function e1(a){this.a=a},
e2:function e2(){},
e3:function e3(a){this.a=a},
e4:function e4(){},
eb:function eb(){},
dG:function dG(a){this.a=a},
dJ:function dJ(a){this.a=a},
dK:function dK(){},
dM:function dM(){},
dF:function dF(a,b,c){this.a=a
this.b=b
this.c=c},
k0(a2,a3,a4,a5,a6){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c=A.c([],t.x),b=t.N,a=A.a2(b),a0=A.a2(b),a1=A.r(b,t.C)
for(s=a6.length,r=0;r<a6.length;a6.length===s||(0,A.e)(a6),++r){q=a6[r]
p=q.a
if(a.j(0,p)){o=q.d.i(0,"title")
o.toString
B.a.j(c,new A.bt(p,A.C(o)))}a0.X(0,q.e)
for(p=q.f,p=new A.aJ(p,p.r,p.e,A.j(p).h("aJ<1,2>"));p.k();){o=p.d
a1.n(0,o.a,o.b)}}n=A.r(b,t.Z)
for(s=a2.length,p=t.j,o=t.G,r=0;r<a2.length;a2.length===s||(0,A.e)(a2),++r){m=a2[r].i(0,"tasks")
if(!p.b(m))continue
for(l=J.w(m);l.k();){k=l.gl()
if(!o.b(k))continue
j=k.i(0,"id")
if(typeof j!="string")continue
i=k.i(0,"holds_minutes")
h=k.i(0,"sources")
g=k.i(0,"temp_c")
f=typeof i=="number"?B.e.a3(i):null
if(p.b(h)){e=A.a2(b)
for(d=J.w(h);d.k();)e.j(0,A.f(d.gl()))}else e=B.q
d=J.a9(k.i(0,"prep"),!0)
n.n(0,j,new A.ak(f,e,d,J.a9(k.i(0,"place"),"oven")&&typeof g=="number"?B.e.a3(g):null))}}return new A.cn(a4,a5.bB(),a3,c,a0,a1,n)},
jU(a,b,c,d,e){var s,r,q,p,o,n,m,l=A.h5(b),k=A.bi(d.a),j=d.b.t(),i=A.c([],t.d)
for(s=d.d,r=s.length,q=t.N,p=t.X,o=0;o<s.length;s.length===r||(0,A.e)(s),++o){n=s[o]
i.push(A.o(["id",n.a,"title",n.b],q,p))}s=d.e
s=A.W(s,A.j(s).c)
r=t.K
s=A.o(["serve_at",k,"kitchen",j,"cooks",d.c,"dishes",i,"required_sources",s],q,r)
i=A.c([],t.u)
for(k=A.ab(a,0,t.f),j=J.w(k.a),p=k.b,k=new A.q(j,p,A.j(k).h("q<1>"));k.k();){m=k.c
m=m>=0?new A.E(p+m,j.gl()):A.p(A.Q())
i.push(A.eE(m.b,"breakdowns["+m.a+"]"))}return B.f.a_(A.o(["title",e,"day",l,"servings",c,"setup",s,"breakdowns",a,"draft",A.hb(d,i)],q,r),null)},
h5(a){return B.c.a2(B.b.m(A.eS(a)),4,"0")+"-"+B.c.a2(B.b.m(A.eR(a)),2,"0")+"-"+B.c.a2(B.b.m(A.eQ(a)),2,"0")},
eG:function eG(a,b,c,d,e,f,g){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e
_.f=f
_.r=g},
hZ(a,b){var s=A.a5(a,b)
if(s.F("oven"))return new A.H(A.T(s,"oven",b),A.aB(s,"shelf",b),A.aB(s,"temp_c",b))
if(s.F("hob"))return new A.a6(A.aB(s,"hob",b))
throw A.d(A.D(b+': expected "oven" or "hob"',null))},
i_(a,b){var s,r,q,p,o,n,m,l,k,j,i=null,h="holds_minutes",g=A.a5(a,b),f=A.T(g,"kind",b)
A:{if("hands"===f){s=B.h
break A}if("passive"===f){s=B.n
break A}s=A.p(A.D(b+u.a+f+'"',i))}r=A.T(g,"id",b)
q=A.T(g,"dish",b)
p=A.T(g,"label",b)
o=A.fc(g,"start",b)
n=A.bl(g,"minutes",b)
m=g.i(0,"station")==null?i:A.hZ(g.i(0,"station"),b+".station")
l=g.i(0,"after")==null?B.o:A.c6(g,"after",b)
k=g.i(0,h)==null?i:A.bl(g,h,b)
if(g.i(0,"sources")==null)j=B.q
else{j=A.c6(g,"sources",b)
j=A.cE(j,A.B(j).c)}return new A.P(r,q,p,s,o,n,m,l,k,j,g.i(0,"timer")==null?i:A.d8(g.i(0,"timer"),b+".timer"))},
hY(a){var s,r,q,p,o=A.a5(a,"plan"),n=A.c([],t.w)
for(s=A.ab(A.c5(o,"tasks","plan"),0,t.X),r=J.w(s.a),q=s.b,s=new A.q(r,q,A.j(s).h("q<1>"));s.k();){p=s.c
p=p>=0?new A.E(q+p,r.gl()):A.p(A.Q())
n.push(A.i_(p.b,"plan.tasks["+p.a+"]"))}return new A.cl(n)},
co:function co(a,b){this.a=a
this.b=b},
K:function K(){},
H:function H(a,b,c){this.a=a
this.b=b
this.c=c},
a6:function a6(a){this.a=a},
P:function P(a,b,c,d,e,f,g,h,i,j,k){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e
_.f=f
_.r=g
_.w=h
_.x=i
_.y=j
_.z=k},
d7:function d7(){},
cl:function cl(a){this.a=a},
jV(c2,c3){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c,b,a,a0,a1,a2,a3,a4,a5,a6,a7,a8,a9,b0,b1,b2,b3,b4,b5,b6,b7=t.n,b8=A.c([],b7),b9=t.N,c0=t.v,c1=A.r(b9,c0)
for(s=c3.length,r=0;r<c3.length;c3.length===s||(0,A.e)(c3),++r){q=c3[r]
for(p=q.b,o=p.length,n=q.a,m=0;m<p.length;p.length===o||(0,A.e)(p),++m){l=p[m]
k=l.a
if(c1.F(k))continue
j=new A.J(n,l,b8.length,A.jv(l,c2),A.c([],b7))
B.a.j(b8,j)
c1.n(0,k,j)}}for(s=b8.length,r=0;p=b8.length,r<p;b8.length===s||(0,A.e)(b8),++r){j=b8[r]
for(p=j.b,o=p.w,n=o.length,p=p.a,m=0;m<o.length;o.length===n||(0,A.e)(o),++m){i=o[m]
if(i!==p){k=c1.i(0,i)
if(k!=null)B.a.j(k.e,j)}}}s=t.S
h=new A.en(A.r(b9,s),A.a2(b9),c2)
for(r=0;o=b8.length,r<o;b8.length===p||(0,A.e)(b8),++r){j=b8[r]
o=h.$1(j)
if(typeof o!=="number")return o.b4()
j.f=o-j.d}for(p=t.t,r=0;r<b8.length;b8.length===o||(0,A.e)(b8),++r){j=b8[r]
if(!A.f5(j.b)||j.e.length!==0)continue
n=A.c([],p)
for(k=b8.length,g=j.a,m=0;m<b8.length;b8.length===k||(0,A.e)(b8),++m){f=b8[m]
if(f.a===g){e=f.b
e=e.f===B.i&&!A.f5(e)}else e=!1
if(e)n.push(f.f)}if(n.length!==0)j.f=B.a.T(n,B.u)-j.d}p=A.c([],b7)
for(o=b8.length,r=0;r<b8.length;b8.length===o||(0,A.e)(b8),++r){j=b8[r]
n=j.b
if(n.f!==B.k&&!A.f5(n))p.push(j)}if(p.length!==0){d=new A.M(p,t.d3.a(new A.eg()),t.a).T(0,B.u)
c=new A.ek(A.r(b9,t.y),c2,c1)
p=A.c([],b7)
for(o=b8.length,r=0;r<b8.length;b8.length===o||(0,A.e)(b8),++r){j=b8[r]
if(c.$1(j))p.push(j)}B.a.M(p,new A.eh())
b=A.eN(Math.max(1,c2.c),d,!1,s)
for(o=p.length,n=b.length,r=0;r<p.length;p.length===o||(0,A.e)(p),++r){j=p[r]
for(k=j.e,g=k.length,a=d,m=0;m<g;++m)a=Math.min(a,k[m].f)
for(a0=0,a1=1;a1<n;++a1){k=Math.min(b[a1],a)
if(!(a0>=0&&a0<n))return A.b(b,a0)
if(k>Math.min(b[a0],a))a0=a1}if(!(a0>=0&&a0<n))return A.b(b,a0)
k=Math.min(b[a0],a)-j.d
j.f=k
B.a.n(b,a0,k)}}a2=A.r(b9,s)
for(b9=b8.length,r=0;r<b8.length;b8.length===b9||(0,A.e)(b8),++r){j=b8[r]
s=j.b
a3=s.r
if(s.f===B.i&&a3!=null)a2.aw(j.a,new A.ei(a3))}b9=A.c([],b7)
for(s=b8.length,r=0;r<b8.length;b8.length===s||(0,A.e)(b8),++r){j=b8[r]
if(j.b.f!==B.k)b9.push(j)}B.a.M(b9,A.hc())
s=t.U
a4=A.r(s,t.cR)
a5=A.r(t.aI,s)
a6=new A.em(a4)
for(p=b9.length,o=t._,n=t.Q,k=c2.b,g=k.b,e=t.p,k=k.a,a7=t.B,r=0;r<b9.length;b9.length===p||(0,A.e)(b9),++r){j=b9[r]
a8=j.b
a9=a8.f===B.i
a8=a8.r
a3=a8==null?a2.i(0,j.a):a8
if(a3==null)a3=180
a8=A.c([],e)
b0=j.a
b1=a5.i(0,new A.E(b0,a9))
if(b1!=null)a8.push(b1)
if(a9)for(b1=k.length,m=0;m<k.length;k.length===b1||(0,A.e)(k),++m){f=k[m]
for(b2=f.c,b3=f.a,b4=1;b4<=b2;++b4)a8.push(new A.H(b3,b4,a3))}else for(b5=1;b5<=g;++b5)a8.push(new A.a6(b5))
b1=A.eI(new A.bQ(a8,o.a(new A.ej(a6,j)),n),s)
b6=b1==null?A.eI(a8,s):b1
if(b6==null)if(a9){a8=A.eI(k,a7)
a8=a8==null?null:a8.a
a8=new A.H(a8==null?"oven":a8,1,a3)
b6=a8}else b6=B.ab
j.sb3(new A.ef(a3).$1(b6))
a8=A.h7(b6)
b1=a4.i(0,a8)
if(b1==null){b1=A.c([],b7)
a4.n(0,a8,b1)
a8=b1}else a8=b1
B.a.j(a8,j)
a5.n(0,new A.E(b0,a9),b6)}b7=A.c([],t.w)
b9=A.W(b8,c0)
B.a.M(b9,A.hc())
c0=b9.length
r=0
for(;r<b9.length;b9.length===c0||(0,A.e)(b9),++r){j=b9[r]
s=j.b
p=s.x
b7.push(new A.P(s.a,j.a,s.b,s.c,j.f,j.d,j.r,s.w,s.y,A.cE(p,A.B(p).c),s.Q))}return new A.cl(b7)},
hb(a,b){var s,r,q,p=A.jV(a,b),o=A.h9(a,p),n=p.t(),m=o.length,l=t.d,k=A.c([],l)
for(s=o.length,r=0;r<o.length;o.length===s||(0,A.e)(o),++r)k.push(o[r].t())
l=A.c([],l)
for(s=A.ha(a,p,o),q=s.length,r=0;r<s.length;s.length===q||(0,A.e)(s),++r)l.push(s[r].t())
return A.o(["check","c1","plan",n,"ok",m===0,"violations",k,"clashes",l],t.N,t.X)},
jb(a,b){var s,r=t.v
r.a(a)
r.a(b)
s=B.b.E(a.f,b.f)
return s!==0?s:B.b.E(a.c,b.c)},
h7(a){var s
A:{if(a instanceof A.H){s=new A.H(a.a,a.b,0)
break A}if(a instanceof A.a6){s=a
break A}s=null}return s},
jv(a,b){var s,r,q,p,o=a.Q,n=o==null,m=!n,l=n?0:B.b.P(o.a+59,60)
for(o=a.x,n=o.length,s=b.f,r=0;r<o.length;o.length===n||(0,A.e)(o),++r){q=o[r]
if(!B.c.N(q,"timer:"))continue
p=s.i(0,B.c.aD(q,6))
if(p!=null)l=Math.max(l,B.b.P(p.a+59,60))
m=!0}o=m?a.d:a.e
return Math.max(o,l)},
f5(a){return a.f===B.i&&a.c===B.n&&a.w.length===0&&a.Q==null&&!B.a.U(a.x,new A.dN())},
jo(a,b){var s
if(!a.z){s=a.x
s=s.length!==0&&B.a.a0(s,new A.dL(b))}else s=!0
return s},
en:function en(a,b,c){this.a=a
this.b=b
this.c=c},
eg:function eg(){},
ek:function ek(a,b,c){this.a=a
this.b=b
this.c=c},
el:function el(a,b){this.a=a
this.b=b},
eh:function eh(){},
ei:function ei(a){this.a=a},
em:function em(a){this.a=a},
ef:function ef(a){this.a=a},
ej:function ej(a,b){this.a=a
this.b=b},
J:function J(a,b,c,d,e){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e
_.f=0
_.r=null},
dN:function dN(){},
dL:function dL(a){this.a=a},
eF(a){var s,r,q,p,o,n,m,l,k,j,i,h,g=t.G
if(!g.b(a))throw A.d(B.a8)
s=a.i(0,"dish")
r=a.i(0,"recipe")
q=a.i(0,"servings")
p=a.i(0,"timers")
if(p==null)p=B.P
if(typeof s!="string"||B.c.a8(s).length===0)throw A.d(B.a4)
if(!g.b(r))throw A.d(B.a3)
if(typeof q!="number"||q<=0)throw A.d(B.a6)
if(!g.b(p))throw A.d(B.a0)
o=r.i(0,"required_sources")
if(o==null)o=B.ak
if(!t.j.b(o))throw A.d(B.a2)
g=a.i(0,"recipe_id")
g=A.f(g==null?"":g)
n=t.N
m=A.eM(r,n,t.X)
l=A.c([],t.s)
for(k=J.w(o);k.k();)l.push(A.f(k.gl()))
n=A.r(n,t.C)
for(k=p.gR(),k=k.gq(k);k.k();){j=k.gl()
i=j.a
h=j.b
n.n(0,A.f(i),A.d8(h,"payload.timers."+A.f(i)))}return new A.cm(s,g,q,m,l,n)},
cm:function cm(a,b,c,d,e,f){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e
_.f=f},
hX(a,b){var s,r,q,p,o,n,m,l=A.a5(a,b),k=A.c([],t.A)
for(s=A.ab(A.c5(l,"ovens",b),0,t.X),r=J.w(s.a),q=s.b,s=new A.q(r,q,A.j(s).h("q<1>")),p=b+".ovens[";s.k();){o=s.c
o=o>=0?new A.E(q+o,r.gl()):A.p(A.Q())
n=p+o.a+"]"
m=A.a5(o.b,n)
k.push(new A.b3(A.T(m,"id",n),A.T(m,"name",n),A.aB(m,"shelves",n)))}return new A.ck(k,A.bl(l,"hob_rings",b))},
d8(a,b){var s=A.a5(a,b),r=A.aB(s,"low_seconds",b),q=A.aB(s,"high_seconds",b)
if(q<r)throw A.d(A.D(b+": high_seconds is below low_seconds",null))
return new A.b4(r,q)},
fp(a){var s,r,q,p,o,n,m,l,k,j="setup",i="required_sources",h="holds_minutes",g=A.a5(a,j),f=A.fc(g,"serve_at",j),e=A.hX(g.i(0,"kitchen"),"setup.kitchen"),d=A.jA(g,j),c=A.c([],t.x)
for(s=A.ab(A.c5(g,"dishes",j),0,t.X),r=J.w(s.a),q=s.b,s=new A.q(r,q,A.j(s).h("q<1>"));s.k();){p=s.c
p=p>=0?new A.E(q+p,r.gl()):A.p(A.Q())
o="setup.dishes["+p.a+"]"
n=A.a5(p.b,o)
c.push(new A.bt(A.T(n,"id",o),A.T(n,"title",o)))}if(g.F(i)){s=A.c6(g,i,j)
s=A.cE(s,A.B(s).c)}else s=B.q
if(g.i(0,"timers")==null)r=B.al
else{r=A.r(t.N,t.C)
for(q=A.a5(g.i(0,"timers"),"setup.timers").gR(),q=q.gq(q);q.k();){p=q.gl()
m=p.a
r.n(0,m,A.d8(p.b,'setup.timers["'+m+'"]'))}}if(g.i(0,"holds")==null)q=B.am
else{q=A.r(t.N,t.Z)
for(p=A.a5(g.i(0,"holds"),"setup.holds").gR(),p=p.gq(p);p.k();){o=p.gl()
m=o.a
l='setup.holds["'+m+'"]'
g=A.a5(o.b,l)
o=g.i(0,h)==null?null:A.bl(g,h,l)
if(g.i(0,"sources")==null)k=B.q
else{k=A.c6(g,"sources",l)
k=A.cE(k,A.B(k).c)}q.n(0,m,new A.ak(o,k,A.hj(g,"prep",l),A.hk(g,"temp_c",l)))}}return new A.cn(f,e,d,c,s,r,q)},
jA(a,b){var s,r,q="cooks"
if(t.j.b(a.i(0,q))){s=J.aZ(A.c5(a,q,b).a)
if(s<1)s=1
else if(s>4)s=4
return s}r=A.eB(a,q,b)
if(r<1||r>4)throw A.d(A.D(b+".cooks: expected 1 to 4, got "+r,null))
return r},
b3:function b3(a,b,c){this.a=a
this.b=b
this.c=c},
ck:function ck(a,b){this.a=a
this.b=b},
b4:function b4(a,b){this.a=a
this.b=b},
ak:function ak(a,b,c,d){var _=this
_.a=a
_.b=b
_.c=c
_.d=d},
bt:function bt(a,b){this.a=a
this.b=b},
cn:function cn(a,b,c,d,e,f,g){var _=this
_.a=a
_.b=b
_.c=c
_.d=d
_.e=e
_.f=f
_.r=g},
i0(a){var s,r,q,p,o,n,m,l,k,j,i=null,h=t.G
if(!h.b(a))return i
s=a.i(0,"ovens")
r=a.i(0,"rings")
if(!t.j.b(s)||!h.b(r))return i
q=A.c([],t.e)
for(p=J.w(s);p.k();){o=p.gl()
if(!h.b(o))return i
n=A.cX(o.i(0,"shelves"))
m=A.cX(o.i(0,"sheets"))
if(n==null||n<1||m==null||m<1)return i
B.a.j(q,new A.b5(n,m))}l=A.cX(r.i(0,"small"))
if(l==null)l=0
k=A.cX(r.i(0,"medium"))
if(k==null)k=0
j=A.cX(r.i(0,"large"))
return new A.cq(q,l,k,j==null?0:j)},
jC(a,b){var s,r,q,p=a.length,o=b.length
if(p!==o)return!1
for(s=0;s<p;++s){r=a[s]
if(!(s<o))return A.b(b,s)
q=b[s]
if(!(q.a===r.a&&q.b===r.b))return!1}return!0},
cX(a){var s,r,q
A:{if(A.dI(a)){s=a>=0
r=a}else{r=null
s=!1}if(s){s=r
break A}if(typeof a=="number"){s=a>=0&&a===B.e.aX(a)
q=a}else{q=null
s=!1}if(s){s=J.fg(q)
break A}s=null
break A}return s},
b5:function b5(a,b){this.a=a
this.b=b},
cq:function cq(a,b,c,d){var _=this
_.a=a
_.b=b
_.c=c
_.d=d},
jZ(a){return A.cZ(a,new A.er())},
jY(a){return A.cZ(a,new A.eq())},
jX(a){return A.cZ(a,new A.ep())},
k_(a){return A.cZ(a,new A.es())},
jW(a){return A.cZ(a,new A.eo())},
cZ(a,b){var s,r,q,p,o=null
try{s=B.f.br(a,o)
if(!t.G.b(s)){q=t.N
q=B.f.a_(A.o(["error","expected an object"],q,q),o)
return q}q=B.f.a_(b.$1(A.eM(s,t.N,t.X)),o)
return q}catch(p){q=A.bm(p)
if(q instanceof A.G){r=q
q=t.N
return B.f.a_(A.o(["error",r.a],q,q),o)}else throw p}},
er:function er(){},
eq:function eq(){},
ep:function ep(){},
es:function es(){},
eo:function eo(){},
cY(a){var s,r=new A.dE(a)
if(typeof r=="function")A.p(A.d1("Attempting to rewrap a JS function."))
s=function(b,c){return function(d){return b(c,d,arguments.length)}}(A.iZ,r)
s[$.fd()]=r
return s},
kk(){var s=v.G
s.ansiFeastCheck=A.cY(A.k4())
s.ansiFeastBreakdownProblems=A.cY(A.k3())
s.ansiFeastBreakdownKey=A.cY(A.k2())
s.ansiFeastDraft=A.cY(A.k5())
s.ansiFeastBegin=A.cY(A.k1())},
dE:function dE(a){this.a=a},
h1(a){var s,r,q,p,o="0123456789abcdef",n=a.length,m=n*2,l=new Uint8Array(m)
for(s=0,r=0;s<n;++s){q=a[s]
p=r+1
if(!(r<m))return A.b(l,r)
l[r]=o.charCodeAt(q>>>4&15)
r=p+1
if(!(p<m))return A.b(l,p)
l[p]=o.charCodeAt(q&15)}return A.is(l)},
b2:function b2(a){this.a=a},
cf:function cf(){this.a=null},
cp:function cp(){},
cW:function cW(){},
cV:function cV(a,b,c,d,e){var _=this
_.y=a
_.z=b
_.a=c
_.c=null
_.d=d
_.e=0
_.f=e
_.r=0
_.w=!1},
hl(a){return v.mangledGlobalNames[a]},
kp(a){throw A.N(new A.cD("Field '"+a+"' has been assigned during initialization."),new Error())},
iZ(a,b,c){t.Y.a(a)
if(A.S(c)>=1)return a.$1(b)
return a.$0()},
hf(a,b,c){A.jM(c,t.H,"T","min")
return Math.min(c.a(a),c.a(b))},
bi(a){var s=a<0?"-":"",r=Math.abs(a)
return s+B.c.a2(B.b.m(B.b.P(r,60)),2,"0")+":"+B.c.a2(B.b.m(B.b.a4(r,60)),2,"0")},
a5(a,b){if(t.f.b(a))return a
if(t.G.b(a))return a.an(0,t.N,t.X)
throw A.d(A.D(b+": expected an object",null))},
c5(a,b,c){var s=a.i(0,b)
if(t.j.b(s))return J.hF(s,t.X)
throw A.d(A.D(c+"."+b+": expected a list",null))},
T(a,b,c){var s=a.i(0,b)
if(typeof s=="string"&&B.c.a8(s).length!==0)return s
throw A.d(A.D(c+"."+b+": expected a non-empty string",null))},
eB(a,b,c){var s=a.i(0,b)
if(A.dI(s))return s
if(typeof s=="number"&&s===B.e.aX(s))return B.e.a3(s)
throw A.d(A.D(c+"."+b+": expected a whole number",null))},
hk(a,b,c){if(a.i(0,b)==null)return null
return A.eB(a,b,c)},
bl(a,b,c){var s=A.eB(a,b,c)
if(s>=0)return s
throw A.d(A.D(c+"."+b+": expected zero or more, got "+s,null))},
aB(a,b,c){var s=A.eB(a,b,c)
if(s>0)return s
throw A.d(A.D(c+"."+b+": expected more than zero, got "+s,null))},
fc(a,b,c){var s,r,q,p,o=A.T(a,b,c)
try{s=o
r=$.hA().aT(B.c.a8(s))
if(r==null)A.p(A.D("expected a 24-hour time like 13:30",s))
s=r.b
if(1>=s.length)return A.b(s,1)
q=s[1]
q.toString
q=A.bj(q)
if(2>=s.length)return A.b(s,2)
s=s[2]
s.toString
s=A.bj(s)
return q*60+s}catch(p){if(A.bm(p) instanceof A.G)throw A.d(A.D(c+"."+b+': expected a 24-hour time like 13:30, got "'+A.f(o)+'"',null))
else throw p}},
c6(a,b,c){var s,r,q,p,o,n,m=A.c5(a,b,c),l=A.c([],t.s)
for(s=A.ab(m,0,t.X),r=J.w(s.a),q=s.b,s=new A.q(r,q,A.j(s).h("q<1>")),p=c+"."+b+"[";s.k();){o=s.c
o=o>=0?new A.E(q+o,r.gl()):A.p(A.Q())
n=o.b
if(typeof n=="string"&&B.c.a8(n).length!==0)l.push(n)
else l.push(A.p(A.D(p+o.a+"]: expected a non-empty string",null)))}return l},
hj(a,b,c){var s=a.i(0,b)
if(s==null)return!1
if(A.dH(s))return s
throw A.d(A.D(c+"."+b+": expected true or false",null))}},B={}
var w=[A,J,B]
var $={}
A.eK.prototype={}
J.ct.prototype={
H(a,b){return a===b},
gv(a){return A.cI(a)},
m(a){return"Instance of '"+A.cJ(a)+"'"},
gI(a){return A.aq(A.f3(this))}}
J.cv.prototype={
m(a){return String(a)},
gv(a){return a?519018:218159},
gI(a){return A.aq(t.y)},
$iI:1,
$iy:1}
J.bx.prototype={
H(a,b){return null==b},
m(a){return"null"},
gv(a){return 0},
$iI:1}
J.by.prototype={$ia_:1}
J.as.prototype={
gv(a){return 0},
m(a){return String(a)}}
J.cH.prototype={}
J.aR.prototype={}
J.am.prototype={
m(a){var s=a[$.hn()]
if(s==null)s=a[$.fd()]
if(s==null)return this.b6(a)
return"JavaScript function for "+J.b_(s)},
$ial:1}
J.b7.prototype={
gv(a){return 0},
m(a){return String(a)}}
J.b9.prototype={
gv(a){return 0},
m(a){return String(a)}}
J.m.prototype={
a7(a,b){return new A.ai(a,A.B(a).h("@<1>").A(b).h("ai<1,2>"))},
j(a,b){A.B(a).c.a(b)
a.$flags&1&&A.Z(a,29)
a.push(b)},
X(a,b){var s
A.B(a).h("h<1>").a(b)
a.$flags&1&&A.Z(a,"addAll",2)
if(Array.isArray(b)){this.b8(a,b)
return}for(s=J.w(b);s.k();)a.push(s.gl())},
b8(a,b){var s,r
t.b.a(b)
s=b.length
if(s===0)return
if(a===b)throw A.d(A.O(a))
for(r=0;r<s;++r)a.push(b[r])},
S(a,b,c){var s=A.B(a)
return new A.M(a,s.A(c).h("1(2)").a(b),s.h("@<1>").A(c).h("M<1,2>"))},
V(a,b){var s,r=A.eN(a.length,"",!1,t.N)
for(s=0;s<a.length;++s)this.n(r,s,A.f(a[s]))
return r.join(b)},
T(a,b){var s,r,q
A.B(a).h("1(1,1)").a(b)
s=a.length
if(s===0)throw A.d(A.Q())
if(0>=s)return A.b(a,0)
r=a[0]
for(q=1;q<s;++q){r=b.$2(r,a[q])
if(s!==a.length)throw A.d(A.O(a))}return r},
D(a,b){if(!(b>=0&&b<a.length))return A.b(a,b)
return a[b]},
aa(a,b,c){if(b<0||b>a.length)throw A.d(A.a7(b,0,a.length,"start",null))
if(c==null)c=a.length
else if(c<b||c>a.length)throw A.d(A.a7(c,b,a.length,"end",null))
if(b===c)return A.c([],A.B(a))
return A.c(a.slice(b,c),A.B(a))},
b5(a,b){return this.aa(a,b,null)},
gap(a){if(a.length>0)return a[0]
throw A.d(A.Q())},
gaW(a){var s=a.length
if(s>0)return a[s-1]
throw A.d(A.Q())},
gY(a){var s=a.length
if(s===1){if(0>=s)return A.b(a,0)
return a[0]}if(s===0)throw A.d(A.Q())
throw A.d(A.fr())},
U(a,b){var s,r
A.B(a).h("y(1)").a(b)
s=a.length
for(r=0;r<s;++r){if(b.$1(a[r]))return!0
if(a.length!==s)throw A.d(A.O(a))}return!1},
a0(a,b){var s,r
A.B(a).h("y(1)").a(b)
s=a.length
for(r=0;r<s;++r){if(!b.$1(a[r]))return!1
if(a.length!==s)throw A.d(A.O(a))}return!0},
M(a,b){var s,r,q,p,o,n=A.B(a)
n.h("a(1,1)?").a(b)
a.$flags&2&&A.Z(a,"sort")
s=a.length
if(s<2)return
if(b==null)b=J.jf()
if(s===2){r=a[0]
q=a[1]
n=b.$2(r,q)
if(typeof n!=="number")return n.aB()
if(n>0){a[0]=q
a[1]=r}return}p=0
if(n.c.b(null))for(o=0;o<a.length;++o)if(a[o]===void 0){a[o]=null;++p}a.sort(A.jN(b,2))
if(p>0)this.bi(a,p)},
J(a){return this.M(a,null)},
bi(a,b){var s,r=a.length
for(;s=r-1,r>0;r=s)if(a[s]===null){a[s]=void 0;--b
if(b===0)break}},
a1(a,b){var s,r=a.length
if(0>=r)return-1
for(s=0;s<r;++s){if(!(s<a.length))return A.b(a,s)
if(J.a9(a[s],b))return s}return-1},
B(a,b){var s
for(s=0;s<a.length;++s)if(J.a9(a[s],b))return!0
return!1},
gu(a){return a.length===0},
gC(a){return a.length!==0},
m(a){return A.eJ(a,"[","]")},
gq(a){return new J.aC(a,a.length,A.B(a).h("aC<1>"))},
gv(a){return A.cI(a)},
gp(a){return a.length},
i(a,b){if(!(b>=0&&b<a.length))throw A.d(A.dZ(a,b))
return a[b]},
n(a,b,c){A.B(a).c.a(c)
a.$flags&2&&A.Z(a)
if(!(b>=0&&b<a.length))throw A.d(A.dZ(a,b))
a[b]=c},
$il:1,
$ih:1,
$it:1}
J.cu.prototype={
bC(a){var s,r,q
if(!Array.isArray(a))return null
s=a.$flags|0
if((s&4)!==0)r="const, "
else if((s&2)!==0)r="unmodifiable, "
else r=(s&1)!==0?"fixed, ":""
q="Instance of '"+A.cJ(a)+"'"
if(r==="")return q
return q+" ("+r+"length: "+a.length+")"}}
J.d9.prototype={}
J.aC.prototype={
gl(){var s=this.d
return s==null?this.$ti.c.a(s):s},
k(){var s,r=this,q=r.a,p=q.length
if(r.b!==p){q=A.e(q)
throw A.d(q)}s=r.c
if(s>=p){r.d=null
return!1}r.d=q[s]
r.c=s+1
return!0},
$ix:1}
J.aG.prototype={
E(a,b){var s
A.fV(b)
if(a<b)return-1
else if(a>b)return 1
else if(a===b){if(a===0){s=this.gau(b)
if(this.gau(a)===s)return 0
if(this.gau(a))return-1
return 1}return 0}else if(isNaN(a)){if(isNaN(b))return 0
return 1}else return-1},
gau(a){return a===0?1/a<0:a<0},
a3(a){var s
if(a>=-2147483648&&a<=2147483647)return a|0
if(isFinite(a)){s=a<0?Math.ceil(a):Math.floor(a)
return s+0}throw A.d(A.dk(""+a+".toInt()"))},
aX(a){if(a<0)return-Math.round(-a)
else return Math.round(a)},
m(a){if(a===0&&1/a<0)return"-0.0"
else return""+a},
gv(a){var s,r,q,p,o=a|0
if(a===o)return o&536870911
s=Math.abs(a)
r=Math.log(s)/0.6931471805599453|0
q=Math.pow(2,r)
p=s<1?s/q:q/s
return((p*9007199254740992|0)+(p*3542243181176521|0))*599197+r*1259&536870911},
a4(a,b){var s=a%b
if(s===0)return 0
if(s>0)return s
return s+b},
P(a,b){return(a|0)===a?a/b|0:this.bl(a,b)},
bl(a,b){var s=a/b
if(s>=-2147483648&&s<=2147483647)return s|0
if(s>0){if(s!==1/0)return Math.floor(s)}else if(s>-1/0)return Math.ceil(s)
throw A.d(A.dk("Result of truncating division is "+A.f(s)+": "+A.f(a)+" ~/ "+b))},
aN(a,b){var s
if(a>0)s=this.bk(a,b)
else{s=b>31?31:b
s=a>>s>>>0}return s},
bk(a,b){return b>31?0:a>>>b},
gI(a){return A.aq(t.H)},
$iag:1,
$ic4:1,
$ia0:1}
J.bw.prototype={
gI(a){return A.aq(t.S)},
$iI:1,
$ia:1}
J.cw.prototype={
gI(a){return A.aq(t.i)},
$iI:1}
J.aH.prototype={
N(a,b){var s=b.length
if(s>a.length)return!1
return b===a.substring(0,s)},
W(a,b,c){return a.substring(b,A.fB(b,c,a.length))},
aD(a,b){return this.W(a,b,null)},
a8(a){var s,r,q,p=a.trim(),o=p.length
if(o===0)return p
if(0>=o)return A.b(p,0)
if(p.charCodeAt(0)===133){s=J.i5(p,1)
if(s===o)return""}else s=0
r=o-1
if(!(r>=0))return A.b(p,r)
q=p.charCodeAt(r)===133?J.i6(p,r):o
if(s===0&&q===o)return p
return p.substring(s,q)},
b2(a,b){var s,r
if(0>=b)return""
if(b===1||a.length===0)return a
if(b!==b>>>0)throw A.d(B.Y)
for(s=a,r="";;){if((b&1)===1)r=s+r
b=b>>>1
if(b===0)break
s+=s}return r},
a2(a,b,c){var s=b-a.length
if(s<=0)return a
return this.b2(c,s)+a},
E(a,b){var s
A.C(b)
if(a===b)s=0
else s=a<b?-1:1
return s},
m(a){return a},
gv(a){var s,r,q
for(s=a.length,r=0,q=0;q<s;++q){r=r+a.charCodeAt(q)&536870911
r=r+((r&524287)<<10)&536870911
r^=r>>6}r=r+((r&67108863)<<3)&536870911
r^=r>>11
return r+((r&16383)<<15)&536870911},
gI(a){return A.aq(t.N)},
gp(a){return a.length},
$iI:1,
$iag:1,
$idf:1,
$ii:1}
A.au.prototype={
gq(a){return new A.bn(J.w(this.gO()),A.j(this).h("bn<1,2>"))},
gp(a){return J.aZ(this.gO())},
gu(a){return J.eD(this.gO())},
gC(a){return J.ff(this.gO())},
D(a,b){return A.j(this).y[1].a(J.d0(this.gO(),b))},
B(a,b){return J.hG(this.gO(),b)},
m(a){return J.b_(this.gO())}}
A.bn.prototype={
k(){return this.a.k()},
gl(){return this.$ti.y[1].a(this.a.gl())},
$ix:1}
A.aD.prototype={
gO(){return this.a}}
A.bT.prototype={$il:1}
A.bS.prototype={
i(a,b){return this.$ti.y[1].a(J.hC(this.a,b))},
$il:1,
$it:1}
A.ai.prototype={
a7(a,b){return new A.ai(this.a,this.$ti.h("@<1>").A(b).h("ai<1,2>"))},
gO(){return this.a}}
A.aE.prototype={
an(a,b,c){return new A.aE(this.a,this.$ti.h("@<1,2>").A(b).A(c).h("aE<1,2,3,4>"))},
F(a){return this.a.F(a)},
i(a,b){return this.$ti.h("4?").a(this.a.i(0,b))},
L(a,b){this.a.L(0,new A.d3(this,this.$ti.h("~(3,4)").a(b)))},
gG(){var s=this.$ti
return A.fm(this.a.gG(),s.c,s.y[2])},
gp(a){var s=this.a
return s.gp(s)},
gu(a){var s=this.a
return s.gu(s)},
gR(){return this.a.gR().S(0,new A.d2(this),this.$ti.h("A<3,4>"))}}
A.d3.prototype={
$2(a,b){var s=this.a.$ti
s.c.a(a)
s.y[1].a(b)
this.b.$2(s.y[2].a(a),s.y[3].a(b))},
$S(){return this.a.$ti.h("~(1,2)")}}
A.d2.prototype={
$1(a){var s=this.a.$ti
s.h("A<1,2>").a(a)
return new A.A(s.y[2].a(a.a),s.y[3].a(a.b),s.h("A<3,4>"))},
$S(){return this.a.$ti.h("A<3,4>(A<1,2>)")}}
A.cD.prototype={
m(a){return"LateInitializationError: "+this.a}}
A.dg.prototype={}
A.l.prototype={}
A.V.prototype={
gq(a){var s=this
return new A.aM(s,s.gp(s),A.j(s).h("aM<V.E>"))},
gu(a){return this.gp(this)===0},
B(a,b){var s,r=this,q=r.gp(r)
for(s=0;s<q;++s){if(J.a9(r.D(0,s),b))return!0
if(q!==r.gp(r))throw A.d(A.O(r))}return!1},
V(a,b){var s,r,q,p=this,o=p.gp(p)
if(b.length!==0){if(o===0)return""
s=A.f(p.D(0,0))
if(o!==p.gp(p))throw A.d(A.O(p))
for(r=s,q=1;q<o;++q){r=r+b+A.f(p.D(0,q))
if(o!==p.gp(p))throw A.d(A.O(p))}return r.charCodeAt(0)==0?r:r}else{for(q=0,r="";q<o;++q){r+=A.f(p.D(0,q))
if(o!==p.gp(p))throw A.d(A.O(p))}return r.charCodeAt(0)==0?r:r}},
S(a,b,c){var s=A.j(this)
return new A.M(this,s.A(c).h("1(V.E)").a(b),s.h("@<V.E>").A(c).h("M<1,2>"))},
T(a,b){var s,r,q,p=this
A.j(p).h("V.E(V.E,V.E)").a(b)
s=p.gp(p)
if(s===0)throw A.d(A.Q())
r=p.D(0,0)
for(q=1;q<s;++q){r=b.$2(r,p.D(0,q))
if(s!==p.gp(p))throw A.d(A.O(p))}return r},
aA(a,b){var s=A.W(this,A.j(this).h("V.E"))
return s},
aY(a){return this.aA(0,!0)}}
A.aM.prototype={
gl(){var s=this.d
return s==null?this.$ti.c.a(s):s},
k(){var s,r=this,q=r.a,p=J.az(q),o=p.gp(q)
if(r.b!==o)throw A.d(A.O(q))
s=r.c
if(s>=o){r.d=null
return!1}r.d=p.D(q,s);++r.c
return!0},
$ix:1}
A.aN.prototype={
gq(a){return new A.bC(J.w(this.a),this.b,A.j(this).h("bC<1,2>"))},
gp(a){return J.aZ(this.a)},
gu(a){return J.eD(this.a)},
D(a,b){return this.b.$1(J.d0(this.a,b))}}
A.bs.prototype={$il:1}
A.bC.prototype={
k(){var s=this,r=s.b
if(r.k()){s.a=s.c.$1(r.gl())
return!0}s.a=null
return!1},
gl(){var s=this.a
return s==null?this.$ti.y[1].a(s):s},
$ix:1}
A.M.prototype={
gp(a){return J.aZ(this.a)},
D(a,b){return this.b.$1(J.d0(this.a,b))}}
A.bQ.prototype={
gq(a){return new A.bR(J.w(this.a),this.b,this.$ti.h("bR<1>"))}}
A.bR.prototype={
k(){var s,r
for(s=this.a,r=this.b;s.k();)if(r.$1(s.gl()))return!0
return!1},
gl(){return this.a.gl()},
$ix:1}
A.bv.prototype={
gp(a){return J.aZ(this.a)},
gu(a){return J.eD(this.a)},
gC(a){return J.ff(this.a)},
D(a,b){return new A.E(b+this.b,J.d0(this.a,b))},
B(a,b){return!1},
gq(a){return new A.q(J.w(this.a),this.b,A.j(this).h("q<1>"))}}
A.br.prototype={
B(a,b){return!1},
$il:1}
A.q.prototype={
k(){if(++this.c>=0&&this.a.k())return!0
this.c=-2
return!1},
gl(){var s=this.c
return s>=0?new A.E(this.b+s,this.a.gl()):A.p(A.Q())},
$ix:1}
A.aF.prototype={}
A.c3.prototype={}
A.E.prototype={$r:"+(1,2)",$s:1}
A.bW.prototype={$r:"+exact,minutes(1,2)",$s:2}
A.bd.prototype={$r:"+exact,tasks(1,2)",$s:3}
A.bX.prototype={$r:"+from,index,thing,to(1,2,3,4)",$s:5}
A.bo.prototype={
an(a,b,c){var s=A.j(this)
return A.fx(this,s.c,s.y[1],b,c)},
gu(a){return this.gp(this)===0},
gC(a){return this.gp(this)!==0},
m(a){return A.eO(this)},
gR(){return new A.be(this.bu(),A.j(this).h("be<A<1,2>>"))},
bu(){var s=this
return function(){var r=0,q=1,p=[],o,n,m,l,k
return function $async$gR(a,b,c){if(b===1){p.push(c)
r=q}for(;;)switch(r){case 0:o=s.gG(),o=o.gq(o),n=A.j(s),m=n.y[1],n=n.h("A<1,2>")
case 2:if(!o.k()){r=3
break}l=o.gl()
k=s.i(0,l)
r=4
return a.b=new A.A(l,k==null?m.a(k):k,n),1
case 4:r=2
break
case 3:return 0
case 1:return a.c=p.at(-1),3}}}},
$iX:1}
A.aj.prototype={
gp(a){return this.b.length},
gaJ(){var s=this.$keys
if(s==null){s=Object.keys(this.a)
this.$keys=s}return s},
F(a){if(typeof a!="string")return!1
if("__proto__"===a)return!1
return this.a.hasOwnProperty(a)},
i(a,b){if(!this.F(b))return null
return this.b[this.a[b]]},
L(a,b){var s,r,q,p
this.$ti.h("~(1,2)").a(b)
s=this.gaJ()
r=this.b
for(q=s.length,p=0;p<q;++p)b.$2(s[p],r[p])},
gG(){return new A.aS(this.gaJ(),this.$ti.h("aS<1>"))},
gb_(){return new A.aS(this.b,this.$ti.h("aS<2>"))}}
A.aS.prototype={
gp(a){return this.a.length},
gu(a){return 0===this.a.length},
gC(a){return 0!==this.a.length},
gq(a){var s=this.a
return new A.aT(s,s.length,this.$ti.h("aT<1>"))}}
A.aT.prototype={
gl(){var s=this.d
return s==null?this.$ti.c.a(s):s},
k(){var s=this,r=s.c
if(r>=s.b){s.d=null
return!1}s.d=s.a[r]
s.c=r+1
return!0},
$ix:1}
A.bp.prototype={
j(a,b){A.j(this).c.a(b)
A.hQ()}}
A.bq.prototype={
gp(a){return this.b},
gu(a){return this.b===0},
gC(a){return this.b!==0},
gq(a){var s,r=this,q=r.$keys
if(q==null){q=Object.keys(r.a)
r.$keys=q}s=q
return new A.aT(s,s.length,r.$ti.h("aT<1>"))},
B(a,b){if(typeof b!="string")return!1
if("__proto__"===b)return!1
return this.a.hasOwnProperty(b)},
aZ(a){return A.ia(this,this.$ti.c)}}
A.cs.prototype={
H(a,b){if(b==null)return!1
return b instanceof A.b6&&this.a.H(0,b.a)&&A.f8(this)===A.f8(b)},
gv(a){return A.aP(this.a,A.f8(this),B.d,B.d)},
m(a){var s=B.a.V([A.aq(this.$ti.c)],", ")
return this.a.m(0)+" with "+("<"+s+">")}}
A.b6.prototype={
$2(a,b){return this.a.$1$2(a,b,this.$ti.y[0])},
$S(){return A.kh(A.dY(this.a),this.$ti)}}
A.bL.prototype={}
A.di.prototype={
K(a){var s,r,q=this,p=new RegExp(q.a).exec(a)
if(p==null)return null
s=Object.create(null)
r=q.b
if(r!==-1)s.arguments=p[r+1]
r=q.c
if(r!==-1)s.argumentsExpr=p[r+1]
r=q.d
if(r!==-1)s.expr=p[r+1]
r=q.e
if(r!==-1)s.method=p[r+1]
r=q.f
if(r!==-1)s.receiver=p[r+1]
return s}}
A.bJ.prototype={
m(a){return"Null check operator used on a null value"}}
A.cy.prototype={
m(a){var s,r=this,q="NoSuchMethodError: method not found: '",p=r.b
if(p==null)return"NoSuchMethodError: "+r.a
s=r.c
if(s==null)return q+p+"' ("+r.a+")"
return q+p+"' on '"+s+"' ("+r.a+")"}}
A.cO.prototype={
m(a){var s=this.a
return s.length===0?"Error":"Error: "+s}}
A.de.prototype={
m(a){return"Throw of null ('"+(this.a===null?"null":"undefined")+"' from JavaScript)"}}
A.U.prototype={
m(a){var s=this.constructor,r=s==null?null:s.name
return"Closure '"+A.hm(r==null?"unknown":r)+"'"},
$ial:1,
gbG(){return this},
$C:"$1",
$R:1,
$D:null}
A.ca.prototype={$C:"$0",$R:0}
A.cb.prototype={$C:"$2",$R:2}
A.cM.prototype={}
A.cL.prototype={
m(a){var s=this.$static_name
if(s==null)return"Closure of unknown static method"
return"Closure '"+A.hm(s)+"'"}}
A.b0.prototype={
H(a,b){if(b==null)return!1
if(this===b)return!0
if(!(b instanceof A.b0))return!1
return this.$_target===b.$_target&&this.a===b.a},
gv(a){return(A.hg(this.a)^A.cI(this.$_target))>>>0},
m(a){return"Closure '"+this.$_name+"' of "+("Instance of '"+A.cJ(this.a)+"'")}}
A.cK.prototype={
m(a){return"RuntimeError: "+this.a}}
A.an.prototype={
gp(a){return this.a},
gu(a){return this.a===0},
gC(a){return this.a!==0},
gG(){return new A.aK(this,A.j(this).h("aK<1>"))},
gb_(){return new A.bB(this,A.j(this).h("bB<2>"))},
gR(){return new A.aI(this,A.j(this).h("aI<1,2>"))},
F(a){var s,r
if(typeof a=="string"){s=this.b
if(s==null)return!1
return s[a]!=null}else if(typeof a=="number"&&(a&0x3fffffff)===a){r=this.c
if(r==null)return!1
return r[a]!=null}else return this.bv(a)},
bv(a){var s=this.d
if(s==null)return!1
return this.aq(this.aI(s,a),a)>=0},
i(a,b){var s,r,q,p,o=null
if(typeof b=="string"){s=this.b
if(s==null)return o
r=s[b]
q=r==null?o:r.b
return q}else if(typeof b=="number"&&(b&0x3fffffff)===b){p=this.c
if(p==null)return o
r=p[b]
q=r==null?o:r.b
return q}else return this.bw(b)},
bw(a){var s,r,q=this.d
if(q==null)return null
s=this.aI(q,a)
r=this.aq(s,a)
if(r<0)return null
return s[r].b},
n(a,b,c){var s,r,q=this,p=A.j(q)
p.c.a(b)
p.y[1].a(c)
if(typeof b=="string"){s=q.b
q.aF(s==null?q.b=q.aj():s,b,c)}else if(typeof b=="number"&&(b&0x3fffffff)===b){r=q.c
q.aF(r==null?q.c=q.aj():r,b,c)}else q.bx(b,c)},
bx(a,b){var s,r,q,p,o=this,n=A.j(o)
n.c.a(a)
n.y[1].a(b)
s=o.d
if(s==null)s=o.d=o.aj()
r=o.aU(a)
q=s[r]
if(q==null)s[r]=[o.ak(a,b)]
else{p=o.aq(q,a)
if(p>=0)q[p].b=b
else q.push(o.ak(a,b))}},
aw(a,b){var s,r,q=this,p=A.j(q)
p.c.a(a)
p.h("2()").a(b)
if(q.F(a)){s=q.i(0,a)
return s==null?p.y[1].a(s):s}r=b.$0()
q.n(0,a,r)
return r},
L(a,b){var s,r,q=this
A.j(q).h("~(1,2)").a(b)
s=q.e
r=q.r
while(s!=null){b.$2(s.a,s.b)
if(r!==q.r)throw A.d(A.O(q))
s=s.c}},
aF(a,b,c){var s,r=A.j(this)
r.c.a(b)
r.y[1].a(c)
s=a[b]
if(s==null)a[b]=this.ak(b,c)
else s.b=c},
ak(a,b){var s=this,r=A.j(s),q=new A.da(r.c.a(a),r.y[1].a(b))
if(s.e==null)s.e=s.f=q
else s.f=s.f.c=q;++s.a
s.r=s.r+1&1073741823
return q},
aU(a){return J.a1(a)&1073741823},
aI(a,b){return a[this.aU(b)]},
aq(a,b){var s,r
if(a==null)return-1
s=a.length
for(r=0;r<s;++r)if(J.a9(a[r].a,b))return r
return-1},
m(a){return A.eO(this)},
aj(){var s=Object.create(null)
s["<non-identifier-key>"]=s
delete s["<non-identifier-key>"]
return s},
$ifu:1}
A.da.prototype={}
A.aK.prototype={
gp(a){return this.a.a},
gu(a){return this.a.a===0},
gq(a){var s=this.a
return new A.bA(s,s.r,s.e,this.$ti.h("bA<1>"))},
B(a,b){return this.a.F(b)}}
A.bA.prototype={
gl(){return this.d},
k(){var s,r=this,q=r.a
if(r.b!==q.r)throw A.d(A.O(q))
s=r.c
if(s==null){r.d=null
return!1}else{r.d=s.a
r.c=s.c
return!0}},
$ix:1}
A.bB.prototype={
gp(a){return this.a.a},
gu(a){return this.a.a===0},
gq(a){var s=this.a
return new A.aL(s,s.r,s.e,this.$ti.h("aL<1>"))}}
A.aL.prototype={
gl(){return this.d},
k(){var s,r=this,q=r.a
if(r.b!==q.r)throw A.d(A.O(q))
s=r.c
if(s==null){r.d=null
return!1}else{r.d=s.b
r.c=s.c
return!0}},
$ix:1}
A.aI.prototype={
gp(a){return this.a.a},
gu(a){return this.a.a===0},
gq(a){var s=this.a
return new A.aJ(s,s.r,s.e,this.$ti.h("aJ<1,2>"))}}
A.aJ.prototype={
gl(){var s=this.d
s.toString
return s},
k(){var s,r=this,q=r.a
if(r.b!==q.r)throw A.d(A.O(q))
s=r.c
if(s==null){r.d=null
return!1}else{r.d=new A.A(s.a,s.b,r.$ti.h("A<1,2>"))
r.c=s.c
return!0}},
$ix:1}
A.ew.prototype={
$1(a){return this.a(a)},
$S:13}
A.ex.prototype={
$2(a,b){return this.a(a,b)},
$S:28}
A.ey.prototype={
$1(a){return this.a(A.C(a))},
$S:35}
A.ae.prototype={
m(a){return this.aO(!1)},
aO(a){var s,r,q,p,o,n=this.bc(),m=this.ai(),l=(a?"Record ":"")+"("
for(s=n.length,r="",q=0;q<s;++q,r=", "){l+=r
p=n[q]
if(typeof p=="string")l=l+p+": "
if(!(q<m.length))return A.b(m,q)
o=m[q]
l=a?l+A.fz(o):l+A.f(o)}l+=")"
return l.charCodeAt(0)==0?l:l},
bc(){var s,r=this.$s
while($.dt.length<=r)B.a.j($.dt,null)
s=$.dt[r]
if(s==null){s=this.ba()
B.a.n($.dt,r,s)}return s},
ba(){var s,r,q,p=this.$r,o=p.indexOf("("),n=p.substring(1,o),m=p.substring(o),l=m==="()"?0:m.replace(/[^,]/g,"").length+1,k=A.c(new Array(l),t.J)
for(s=0;s<l;++s)k[s]=s
if(n!==""){r=n.split(",")
s=r.length
for(q=l;s>0;){--q;--s
B.a.n(k,q,r[s])}}k=A.ib(k,!1,t.K)
k.$flags=3
return k}}
A.av.prototype={
ai(){return[this.a,this.b]},
H(a,b){if(b==null)return!1
return b instanceof A.av&&this.$s===b.$s&&J.a9(this.a,b.a)&&J.a9(this.b,b.b)},
gv(a){return A.aP(this.$s,this.a,this.b,B.d)}}
A.bc.prototype={
ai(){return this.a},
H(a,b){if(b==null)return!1
return b instanceof A.bc&&this.$s===b.$s&&A.iF(this.a,b.a)},
gv(a){return A.aP(this.$s,A.eP(this.a),B.d,B.d)}}
A.cx.prototype={
m(a){return"RegExp/"+this.a+"/"+this.b.flags},
aT(a){var s=this.b.exec(a)
if(s==null)return null
return new A.ds(s)},
$idf:1,
$iip:1}
A.ds.prototype={}
A.aO.prototype={
gI(a){return B.ap},
bn(a,b,c){var s
A.dC(a,b,c)
s=new Uint8Array(a,b)
return s},
aR(a){return this.bn(a,0,null)},
a6(a,b,c){var s
A.dC(a,b,c)
s=new DataView(a,b)
return s},
aQ(a){return this.a6(a,0,null)},
$iI:1,
$iaO:1}
A.bE.prototype={
gZ(a){if(((a.$flags|0)&2)!==0)return new A.dw(a.buffer)
else return a.buffer},
be(a,b,c,d){var s=A.a7(b,0,c,d,null)
throw A.d(s)},
aG(a,b,c,d){if(b>>>0!==b||b>c)this.be(a,b,c,d)}}
A.dw.prototype={
aR(a){var s=A.ig(this.a,0,null)
s.$flags=3
return s},
a6(a,b,c){var s=A.id(this.a,b,c)
s.$flags=3
return s},
aQ(a){return this.a6(0,0,null)}}
A.cF.prototype={
gI(a){return B.aq},
$iI:1,
$ifl:1}
A.ah.prototype={
gp(a){return a.length},
$ib8:1}
A.bD.prototype={
aC(a,b,c,d,e){var s,r,q,p
t.D.a(d)
a.$flags&2&&A.Z(a,5)
s=a.length
this.aG(a,b,s,"start")
this.aG(a,c,s,"end")
if(b>c)A.p(A.a7(b,0,c,null,null))
r=c-b
if(e<0)A.p(A.d1(e))
q=d.length
if(q-e<r)A.p(A.eV("Not enough elements"))
p=e!==0||q!==r?d.subarray(e,e+r):d
a.set(p,b)
return},
$il:1,
$ih:1,
$it:1}
A.bF.prototype={
gI(a){return B.as},
i(a,b){A.f2(b,a,a.length)
return a[b]},
$iI:1}
A.bG.prototype={
gI(a){return B.at},
i(a,b){A.f2(b,a,a.length)
return a[b]},
$iI:1,
$ieW:1}
A.bH.prototype={
gI(a){return B.au},
gp(a){return a.length},
i(a,b){A.f2(b,a,a.length)
return a[b]},
$iI:1,
$ieX:1}
A.bU.prototype={}
A.bV.prototype={}
A.ac.prototype={
h(a){return A.c2(v.typeUniverse,this,a)},
A(a){return A.fS(v.typeUniverse,this,a)}}
A.cR.prototype={}
A.du.prototype={
m(a){return A.Y(this.a,null)}}
A.cQ.prototype={
m(a){return this.a}}
A.bf.prototype={}
A.bZ.prototype={
gl(){var s=this.b
return s==null?this.$ti.c.a(s):s},
bj(a,b){var s,r,q
a=A.S(a)
b=b
s=this.a
for(;;)try{r=s(this,a,b)
return r}catch(q){b=q
a=1}},
k(){var s,r,q,p,o=this,n=null,m=0
for(;;){s=o.d
if(s!=null)try{if(s.k()){o.b=s.gl()
return!0}else o.d=null}catch(r){n=r
m=1
o.d=null}q=o.bj(m,n)
if(1===q)return!0
if(0===q){o.b=null
p=o.e
if(p==null||p.length===0){o.a=A.fM
return!1}if(0>=p.length)return A.b(p,-1)
o.a=p.pop()
m=0
n=null
continue}if(2===q){m=0
n=null
continue}if(3===q){n=o.c
o.c=null
p=o.e
if(p==null||p.length===0){o.b=null
o.a=A.fM
throw n
return!1}if(0>=p.length)return A.b(p,-1)
o.a=p.pop()
m=1
continue}throw A.d(A.eV("sync*"))}return!1},
bH(a){var s,r,q=this
if(a instanceof A.be){s=a.a()
r=q.e
if(r==null)r=q.e=[]
B.a.j(r,q.a)
q.a=s
return 2}else{q.d=J.w(a)
return 2}},
$ix:1}
A.be.prototype={
gq(a){return new A.bZ(this.a(),this.$ti.h("bZ<1>"))}}
A.ad.prototype={
al(){return new A.ad(A.j(this).h("ad<1>"))},
gq(a){var s=this,r=new A.aU(s,s.r,A.j(s).h("aU<1>"))
r.c=s.e
return r},
gp(a){return this.a},
gu(a){return this.a===0},
gC(a){return this.a!==0},
B(a,b){var s,r
if(typeof b=="string"&&b!=="__proto__"){s=this.b
if(s==null)return!1
return t.g.a(s[b])!=null}else if(typeof b=="number"&&(b&1073741823)===b){r=this.c
if(r==null)return!1
return t.g.a(r[b])!=null}else return this.bb(b)},
bb(a){var s=this.d
if(s==null)return!1
return this.ah(s[this.ad(a)],a)>=0},
j(a,b){var s,r,q=this
A.j(q).c.a(b)
if(typeof b=="string"&&b!=="__proto__"){s=q.b
return q.aH(s==null?q.b=A.eY():s,b)}else if(typeof b=="number"&&(b&1073741823)===b){r=q.c
return q.aH(r==null?q.c=A.eY():r,b)}else return q.b7(b)},
b7(a){var s,r,q,p=this
A.j(p).c.a(a)
s=p.d
if(s==null)s=p.d=A.eY()
r=p.ad(a)
q=s[r]
if(q==null)s[r]=[p.ac(a)]
else{if(p.ah(q,a)>=0)return!1
q.push(p.ac(a))}return!0},
az(a,b){var s=this
if(typeof b=="string"&&b!=="__proto__")return s.aM(s.b,b)
else if(typeof b=="number"&&(b&1073741823)===b)return s.aM(s.c,b)
else return s.bh(b)},
bh(a){var s,r,q,p,o=this,n=o.d
if(n==null)return!1
s=o.ad(a)
r=n[s]
q=o.ah(r,a)
if(q<0)return!1
p=r.splice(q,1)[0]
if(0===r.length)delete n[s]
o.aP(p)
return!0},
aH(a,b){A.j(this).c.a(b)
if(t.g.a(a[b])!=null)return!1
a[b]=this.ac(b)
return!0},
aM(a,b){var s
if(a==null)return!1
s=t.g.a(a[b])
if(s==null)return!1
this.aP(s)
delete a[b]
return!0},
aK(){this.r=this.r+1&1073741823},
ac(a){var s,r=this,q=new A.cU(A.j(r).c.a(a))
if(r.e==null)r.e=r.f=q
else{s=r.f
s.toString
q.c=s
r.f=s.b=q}++r.a
r.aK()
return q},
aP(a){var s=this,r=a.c,q=a.b
if(r==null)s.e=q
else r.b=q
if(q==null)s.f=r
else q.c=r;--s.a
s.aK()},
ad(a){return J.a1(a)&1073741823},
ah(a,b){var s,r
if(a==null)return-1
s=a.length
for(r=0;r<s;++r)if(J.a9(a[r].a,b))return r
return-1},
$ifv:1}
A.cU.prototype={}
A.aU.prototype={
gl(){var s=this.d
return s==null?this.$ti.c.a(s):s},
k(){var s=this,r=s.c,q=s.a
if(s.b!==q.r)throw A.d(A.O(q))
else if(r==null){s.d=null
return!1}else{s.d=s.$ti.h("1?").a(r.a)
s.c=r.b
return!0}},
$ix:1}
A.db.prototype={
$2(a,b){this.a.n(0,this.b.a(a),this.c.a(b))},
$S:30}
A.L.prototype={
gq(a){return new A.aM(a,this.gp(a),A.aA(a).h("aM<L.E>"))},
D(a,b){return this.i(a,b)},
gu(a){return this.gp(a)===0},
gC(a){return!this.gu(a)},
B(a,b){var s,r=this.gp(a)
for(s=0;s<r;++s){if(J.a9(this.i(a,s),b))return!0
if(r!==this.gp(a))throw A.d(A.O(a))}return!1},
S(a,b,c){var s=A.aA(a)
return new A.M(a,s.A(c).h("1(L.E)").a(b),s.h("@<L.E>").A(c).h("M<1,2>"))},
a7(a,b){return new A.ai(a,A.aA(a).h("@<L.E>").A(b).h("ai<1,2>"))},
m(a){return A.eJ(a,"[","]")}}
A.u.prototype={
an(a,b,c){var s=A.j(this)
return A.fx(this,s.h("u.K"),s.h("u.V"),b,c)},
L(a,b){var s,r,q,p=A.j(this)
p.h("~(u.K,u.V)").a(b)
for(s=this.gG(),s=s.gq(s),p=p.h("u.V");s.k();){r=s.gl()
q=this.i(0,r)
b.$2(r,q==null?p.a(q):q)}},
gR(){return this.gG().S(0,new A.dc(this),A.j(this).h("A<u.K,u.V>"))},
F(a){return this.gG().B(0,a)},
gp(a){var s=this.gG()
return s.gp(s)},
gu(a){var s=this.gG()
return s.gu(s)},
m(a){return A.eO(this)},
$iX:1}
A.dc.prototype={
$1(a){var s=this.a,r=A.j(s)
r.h("u.K").a(a)
s=s.i(0,a)
if(s==null)s=r.h("u.V").a(s)
return new A.A(a,s,r.h("A<u.K,u.V>"))},
$S(){return A.j(this.a).h("A<u.K,u.V>(u.K)")}}
A.dd.prototype={
$2(a,b){var s,r=this.a
if(!r.a)this.b.a+=", "
r.a=!1
r=this.b
s=A.f(a)
r.a=(r.a+=s)+": "
s=A.f(b)
r.a+=s},
$S:8}
A.at.prototype={
gu(a){return this.gp(this)===0},
gC(a){return this.gp(this)!==0},
X(a,b){var s
for(s=J.w(A.j(this).h("h<1>").a(b));s.k();)this.j(0,s.gl())},
bp(a){var s
for(s=a.gq(a);s.k();)if(!this.B(0,s.gl()))return!1
return!0},
aS(a){var s,r,q=this.aZ(0)
for(s=this.gq(this);s.k();){r=s.gl()
if(a.B(0,r))q.az(0,r)}return q},
gY(a){var s,r=this
if(r.gp(r)>1)throw A.d(A.fr())
s=r.gq(r)
if(!s.k())throw A.d(A.Q())
return s.gl()},
m(a){return A.eJ(this,"{","}")},
a0(a,b){var s
A.j(this).h("y(1)").a(b)
for(s=this.gq(this);s.k();)if(!b.$1(s.gl()))return!1
return!0},
V(a,b){var s,r,q=this.gq(this)
if(!q.k())return""
s=J.b_(q.gl())
if(!q.k())return s
if(b.length===0){r=s
do r+=A.f(q.gl())
while(q.k())}else{r=s
do r=r+b+A.f(q.gl())
while(q.k())}return r.charCodeAt(0)==0?r:r},
U(a,b){var s
A.j(this).h("y(1)").a(b)
for(s=this.gq(this);s.k();)if(b.$1(s.gl()))return!0
return!1},
D(a,b){var s,r
A.eT(b,"index")
s=this.gq(this)
for(r=b;s.k();){if(r===0)return s.gl();--r}throw A.d(A.eH(b,b-r,this,"index"))},
$il:1,
$ih:1,
$iaQ:1}
A.bY.prototype={
aS(a){var s,r,q,p=this,o=p.al()
for(s=A.fI(p,p.r,A.j(p).c),r=s.$ti.c;s.k();){q=s.d
if(q==null)q=r.a(q)
if(!a.B(0,q))o.j(0,q)}return o},
by(a){var s,r,q,p=this,o=p.al()
for(s=A.fI(p,p.r,A.j(p).c),r=s.$ti.c;s.k();){q=s.d
if(q==null)q=r.a(q)
if(a.B(0,q))o.j(0,q)}return o},
aZ(a){var s=this.al()
s.X(0,this)
return s}}
A.cS.prototype={
i(a,b){var s,r=this.b
if(r==null)return this.c.i(0,b)
else if(typeof b!="string")return null
else{s=r[b]
return typeof s=="undefined"?this.bg(b):s}},
gp(a){return this.b==null?this.c.a:this.a5().length},
gu(a){return this.gp(0)===0},
gG(){if(this.b==null){var s=this.c
return new A.aK(s,A.j(s).h("aK<1>"))}return new A.cT(this)},
F(a){if(this.b==null)return this.c.F(a)
return Object.prototype.hasOwnProperty.call(this.a,a)},
L(a,b){var s,r,q,p,o=this
t.cQ.a(b)
if(o.b==null)return o.c.L(0,b)
s=o.a5()
for(r=0;r<s.length;++r){q=s[r]
p=o.b[q]
if(typeof p=="undefined"){p=A.dD(o.a[q])
o.b[q]=p}b.$2(q,p)
if(s!==o.c)throw A.d(A.O(o))}},
a5(){var s=t.aL.a(this.c)
if(s==null)s=this.c=A.c(Object.keys(this.a),t.s)
return s},
bg(a){var s
if(!Object.prototype.hasOwnProperty.call(this.a,a))return null
s=A.dD(this.a[a])
return this.b[a]=s}}
A.cT.prototype={
gp(a){return this.a.gp(0)},
D(a,b){var s=this.a
if(s.b==null)s=s.gG().D(0,b)
else{s=s.a5()
if(!(b>=0&&b<s.length))return A.b(s,b)
s=s[b]}return s},
gq(a){var s=this.a
if(s.b==null){s=s.gG()
s=s.gq(s)}else{s=s.a5()
s=new J.aC(s,s.length,A.B(s).h("aC<1>"))}return s},
B(a,b){return this.a.F(b)}}
A.cc.prototype={}
A.b1.prototype={}
A.bz.prototype={
m(a){var s=A.ch(this.a)
return(this.b!=null?"Converting object to an encodable object failed:":"Converting object did not return an encodable object:")+" "+s}}
A.cA.prototype={
m(a){return"Cyclic error in JSON stringify"}}
A.cz.prototype={
br(a,b){var s=A.jz(a,this.gbs().a)
return s},
a_(a,b){var s=A.iw(a,this.gbt().b,null)
return s},
gbt(){return B.ag},
gbs(){return B.af}}
A.cC.prototype={}
A.cB.prototype={}
A.dq.prototype={
b1(a){var s,r,q,p,o,n,m=a.length
for(s=this.c,r=0,q=0;q<m;++q){p=a.charCodeAt(q)
if(p>92){if(p>=55296){o=p&64512
if(o===55296){n=q+1
n=!(n<m&&(a.charCodeAt(n)&64512)===56320)}else n=!1
if(!n)if(o===56320){o=q-1
o=!(o>=0&&(a.charCodeAt(o)&64512)===55296)}else o=!1
else o=!0
if(o){if(q>r)s.a+=B.c.W(a,r,q)
r=q+1
o=A.R(92)
s.a+=o
o=A.R(117)
s.a+=o
o=A.R(100)
s.a+=o
o=p>>>8&15
o=A.R(o<10?48+o:87+o)
s.a+=o
o=p>>>4&15
o=A.R(o<10?48+o:87+o)
s.a+=o
o=p&15
o=A.R(o<10?48+o:87+o)
s.a+=o}}continue}if(p<32){if(q>r)s.a+=B.c.W(a,r,q)
r=q+1
o=A.R(92)
s.a+=o
switch(p){case 8:o=A.R(98)
s.a+=o
break
case 9:o=A.R(116)
s.a+=o
break
case 10:o=A.R(110)
s.a+=o
break
case 12:o=A.R(102)
s.a+=o
break
case 13:o=A.R(114)
s.a+=o
break
default:o=A.R(117)
s.a+=o
o=A.R(48)
s.a=(s.a+=o)+o
o=p>>>4&15
o=A.R(o<10?48+o:87+o)
s.a+=o
o=p&15
o=A.R(o<10?48+o:87+o)
s.a+=o
break}}else if(p===34||p===92){if(q>r)s.a+=B.c.W(a,r,q)
r=q+1
o=A.R(92)
s.a+=o
o=A.R(p)
s.a+=o}}if(r===0)s.a+=a
else if(r<m)s.a+=B.c.W(a,r,m)},
ab(a){var s,r,q,p
for(s=this.a,r=s.length,q=0;q<r;++q){p=s[q]
if(a==null?p==null:a===p)throw A.d(new A.cA(a,null))}B.a.j(s,a)},
a9(a){var s,r,q,p,o=this
if(o.b0(a))return
o.ab(a)
try{s=o.b.$1(a)
if(!o.b0(s)){q=A.ft(a,null,o.gaL())
throw A.d(q)}q=o.a
if(0>=q.length)return A.b(q,-1)
q.pop()}catch(p){r=A.bm(p)
q=A.ft(a,r,o.gaL())
throw A.d(q)}},
b0(a){var s,r,q=this
if(typeof a=="number"){if(!isFinite(a))return!1
q.c.a+=B.e.m(a)
return!0}else if(a===!0){q.c.a+="true"
return!0}else if(a===!1){q.c.a+="false"
return!0}else if(a==null){q.c.a+="null"
return!0}else if(typeof a=="string"){s=q.c
s.a+='"'
q.b1(a)
s.a+='"'
return!0}else if(t.j.b(a)){q.ab(a)
q.bE(a)
s=q.a
if(0>=s.length)return A.b(s,-1)
s.pop()
return!0}else if(t.G.b(a)){q.ab(a)
r=q.bF(a)
s=q.a
if(0>=s.length)return A.b(s,-1)
s.pop()
return r}else return!1},
bE(a){var s,r,q=this.c
q.a+="["
s=J.az(a)
if(s.gC(a)){this.a9(s.i(a,0))
for(r=1;r<s.gp(a);++r){q.a+=","
this.a9(s.i(a,r))}}q.a+="]"},
bF(a){var s,r,q,p,o,n,m=this,l={}
if(a.gu(a)){m.c.a+="{}"
return!0}s=a.gp(a)*2
r=A.eN(s,null,!1,t.X)
q=l.a=0
l.b=!0
a.L(0,new A.dr(l,r))
if(!l.b)return!1
p=m.c
p.a+="{"
for(o='"';q<s;q+=2,o=',"'){p.a+=o
m.b1(A.C(r[q]))
p.a+='":'
n=q+1
if(!(n<s))return A.b(r,n)
m.a9(r[n])}p.a+="}"
return!0}}
A.dr.prototype={
$2(a,b){var s,r
if(typeof a!="string")this.a.b=!1
s=this.b
r=this.a
B.a.n(s,r.a++,a)
B.a.n(s,r.a++,b)},
$S:8}
A.dp.prototype={
gaL(){var s=this.c.a
return s.charCodeAt(0)==0?s:s}}
A.cP.prototype={
bq(a){var s,r,q,p,o=a.length,n=A.fB(0,null,o)
if(n===0)return new Uint8Array(0)
s=n*3
r=new Uint8Array(s)
q=new A.dx(r)
if(q.bd(a,0,n)!==n){p=n-1
if(!(p>=0&&p<o))return A.b(a,p)
q.am()}return new Uint8Array(r.subarray(0,A.j_(0,q.b,s)))}}
A.dx.prototype={
am(){var s,r=this,q=r.c,p=r.b,o=r.b=p+1
q.$flags&2&&A.Z(q)
s=q.length
if(!(p<s))return A.b(q,p)
q[p]=239
p=r.b=o+1
if(!(o<s))return A.b(q,o)
q[o]=191
r.b=p+1
if(!(p<s))return A.b(q,p)
q[p]=189},
bm(a,b){var s,r,q,p,o,n=this
if((b&64512)===56320){s=65536+((a&1023)<<10)|b&1023
r=n.c
q=n.b
p=n.b=q+1
r.$flags&2&&A.Z(r)
o=r.length
if(!(q<o))return A.b(r,q)
r[q]=s>>>18|240
q=n.b=p+1
if(!(p<o))return A.b(r,p)
r[p]=s>>>12&63|128
p=n.b=q+1
if(!(q<o))return A.b(r,q)
r[q]=s>>>6&63|128
n.b=p+1
if(!(p<o))return A.b(r,p)
r[p]=s&63|128
return!0}else{n.am()
return!1}},
bd(a,b,c){var s,r,q,p,o,n,m,l,k=this
if(b!==c){s=c-1
if(!(s>=0&&s<a.length))return A.b(a,s)
s=(a.charCodeAt(s)&64512)===55296}else s=!1
if(s)--c
for(s=k.c,r=s.$flags|0,q=s.length,p=a.length,o=b;o<c;++o){if(!(o<p))return A.b(a,o)
n=a.charCodeAt(o)
if(n<=127){m=k.b
if(m>=q)break
k.b=m+1
r&2&&A.Z(s)
s[m]=n}else{m=n&64512
if(m===55296){if(k.b+4>q)break
m=o+1
if(!(m<p))return A.b(a,m)
if(k.bm(n,a.charCodeAt(m)))o=m}else if(m===56320){if(k.b+3>q)break
k.am()}else if(n<=2047){m=k.b
l=m+1
if(l>=q)break
k.b=l
r&2&&A.Z(s)
if(!(m<q))return A.b(s,m)
s[m]=n>>>6|192
k.b=l+1
s[l]=n&63|128}else{m=k.b
if(m+2>=q)break
l=k.b=m+1
r&2&&A.Z(s)
if(!(m<q))return A.b(s,m)
s[m]=n>>>12|224
m=k.b=l+1
if(!(l<q))return A.b(s,l)
s[l]=n>>>6&63|128
k.b=m+1
if(!(m<q))return A.b(s,m)
s[m]=n&63|128}}}return o}}
A.d4.prototype={
$0(){var s=this
return A.p(A.d1("("+s.a+", "+s.b+", "+s.c+", "+s.d+", "+s.e+", "+s.f+", "+s.r+", "+s.w+")"))},
$S:29}
A.ar.prototype={
H(a,b){if(b==null)return!1
return b instanceof A.ar&&this.a===b.a&&this.b===b.b&&this.c===b.c},
gv(a){return A.aP(this.a,this.b,B.d,B.d)},
E(a,b){var s
t.k.a(b)
s=B.b.E(this.a,b.a)
if(s!==0)return s
return B.b.E(this.b,b.b)},
m(a){var s=this,r=A.hT(A.eS(s)),q=A.ce(A.eR(s)),p=A.ce(A.eQ(s)),o=A.ce(A.ih(s)),n=A.ce(A.ij(s)),m=A.ce(A.ik(s)),l=A.fo(A.ii(s)),k=s.b,j=k===0?"":A.fo(k)
k=r+"-"+q
if(s.c)return k+"-"+p+" "+o+":"+n+":"+m+"."+l+j+"Z"
else return k+"-"+p+" "+o+":"+n+":"+m+"."+l+j},
$iag:1}
A.d5.prototype={
$1(a){if(a==null)return 0
return A.bj(a)},
$S:12}
A.d6.prototype={
$1(a){var s,r,q
if(a==null)return 0
for(s=a.length,r=0,q=0;q<6;++q){r*=10
if(q<s){if(!(q<s))return A.b(a,q)
r+=a.charCodeAt(q)^48}}return r},
$S:12}
A.dl.prototype={
m(a){return this.ae()}}
A.v.prototype={}
A.c8.prototype={
m(a){var s=this.a
if(s!=null)return"Assertion failed: "+A.ch(s)
return"Assertion failed"}}
A.bO.prototype={}
A.af.prototype={
gag(){return"Invalid argument"+(!this.a?"(s)":"")},
gaf(){return""},
m(a){var s=this,r=s.c,q=r==null?"":" ("+r+")",p=s.d,o=p==null?"":": "+A.f(p),n=s.gag()+q+o
if(!s.a)return n
return n+s.gaf()+": "+A.ch(s.gar())},
gar(){return this.b}}
A.bK.prototype={
gar(){return A.fW(this.b)},
gag(){return"RangeError"},
gaf(){var s,r=this.e,q=this.f
if(r==null)s=q!=null?": Not less than or equal to "+A.f(q):""
else if(q==null)s=": Not greater than or equal to "+A.f(r)
else if(q>r)s=": Not in inclusive range "+A.f(r)+".."+A.f(q)
else s=q<r?": Valid value range is empty":": Only valid value is "+A.f(r)
return s}}
A.cr.prototype={
gar(){return A.S(this.b)},
gag(){return"RangeError"},
gaf(){if(A.S(this.b)<0)return": index must not be negative"
var s=this.f
if(s===0)return": no indices are valid"
return": index should be less than "+s},
gp(a){return this.f}}
A.bP.prototype={
m(a){return"Unsupported operation: "+this.a}}
A.cN.prototype={
m(a){return"UnimplementedError: "+this.a}}
A.ba.prototype={
m(a){return"Bad state: "+this.a}}
A.cd.prototype={
m(a){var s=this.a
if(s==null)return"Concurrent modification during iteration."
return"Concurrent modification during iteration: "+A.ch(s)+"."}}
A.cG.prototype={
m(a){return"Out of Memory"},
$iv:1}
A.bN.prototype={
m(a){return"Stack Overflow"},
$iv:1}
A.dm.prototype={
m(a){return"Exception: "+this.a}}
A.G.prototype={
m(a){var s=this.a,r=""!==s?"FormatException: "+s:"FormatException",q=this.b
if(typeof q=="string"){if(q.length>78)q=B.c.W(q,0,75)+"..."
return r+"\n"+q}else return r}}
A.h.prototype={
a7(a,b){return A.fm(this,A.j(this).h("h.E"),b)},
S(a,b,c){var s=A.j(this)
return A.ic(this,s.A(c).h("1(h.E)").a(b),s.h("h.E"),c)},
B(a,b){var s
for(s=this.gq(this);s.k();)if(J.a9(s.gl(),b))return!0
return!1},
aA(a,b){var s=A.W(this,A.j(this).h("h.E"))
return s},
aY(a){return this.aA(0,!0)},
gp(a){var s,r=this.gq(this)
for(s=0;r.k();)++s
return s},
gu(a){return!this.gq(this).k()},
gC(a){return!this.gu(this)},
D(a,b){var s,r
A.eT(b,"index")
s=this.gq(this)
for(r=b;s.k();){if(r===0)return s.gl();--r}throw A.d(A.eH(b,b-r,this,"index"))},
m(a){return A.i1(this,"(",")")}}
A.A.prototype={
m(a){return"MapEntry("+A.f(this.a)+": "+A.f(this.b)+")"}}
A.bI.prototype={
gv(a){return A.k.prototype.gv.call(this,0)},
m(a){return"null"}}
A.k.prototype={$ik:1,
H(a,b){return this===b},
gv(a){return A.cI(this)},
m(a){return"Instance of '"+A.cJ(this)+"'"},
gI(a){return A.ka(this)},
toString(){return this.m(this)}}
A.bb.prototype={
gp(a){return this.a.length},
m(a){var s=this.a
return s.charCodeAt(0)==0?s:s},
$iir:1}
A.cg.prototype={}
A.bu.prototype={
ae(){return"FeastPlace."+this.b}}
A.cj.prototype={}
A.ci.prototype={}
A.dB.prototype={
$1(a){a.toString
return A.C(a)},
$S:19}
A.z.prototype={
ae(){return"FeastRule."+this.b}}
A.n.prototype={
t(){var s,r=A.r(t.N,t.X)
r.n(0,"rule",this.a.b)
r.n(0,"message",this.b)
s=this.c
if(s.length!==0)r.n(0,"tasks",s)
return r},
m(a){return this.b}}
A.dP.prototype={
$0(){return this.a},
$S:11}
A.dX.prototype={
$1(a){var s=this.a.ao(a.b),r=s==null?null:s.b
s='"'+a.c
return r==null?s+'"':s+'" ('+r+")"},
$S:18}
A.dO.prototype={
$1(a){return A.bi(a)},
$S:17}
A.dQ.prototype={
$1(a){return t.I.a(a).b===this.a.a},
$S:6}
A.dR.prototype={
$1(a){var s=this.b.i(0,A.C(a))
s.toString
return this.a.$1(s)},
$S:0}
A.dS.prototype={
$1(a){return A.jx(t.I.a(a),this.a)},
$S:6}
A.dU.prototype={
$1(a){var s,r=a.c
if(r.length===0)r=-1
else{s=A.B(r)
s=new A.M(r,s.h("a(1)").a(new A.dV(this.a)),s.h("M<1,a>")).T(0,new A.dW())
r=s}return r},
$S:15}
A.dV.prototype={
$1(a){var s=this.a.i(0,A.C(a))
return s==null?-1:s},
$S:14}
A.dW.prototype={
$2(a,b){A.S(a)
A.S(b)
return a<b?a:b},
$S:3}
A.dT.prototype={
$2(a,b){var s,r,q,p,o=t.ad
o.a(a)
o.a(b)
o=a.b
s=b.b
r=B.b.E(o.a.a,s.a.a)
if(r!==0)return r
q=this.a
p=J.fe(q.$1(o),q.$1(s))
return p!==0?p:B.b.E(a.a,b.a)},
$S:16}
A.dz.prototype={
$1(a){var s,r,q,p,o,n,m,l,k,j,i,h=this,g=h.a,f=a.a,e=g.i(0,f)
if(e!=null)return e
s=h.b
if(!s.j(0,f))return 0
r=h.c.i(0,f)
if(r==null)r=B.ai
q=r.length
p=h.d.b
o=0
n=0
for(;n<r.length;r.length===q||(0,A.e)(r),++n){m=r[n]
if(m.b!==p)continue
l=m.z!=null||m.y.U(0,new A.dA())
k=m.d===B.h||l?m.f:0
j=h.$1(m)
if(typeof j!=="number")return A.kc(j)
i=k+j
if(i>o)o=i}s.az(0,f)
g.n(0,f,o)
return o},
$S:5}
A.dA.prototype={
$1(a){return B.c.N(A.C(a),"timer:")},
$S:1}
A.aa.prototype={
t(){var s=this
return A.o(["when",A.bi(s.a)+"\u2013"+A.bi(s.b),"on",s.c,"tasks",s.d,"violations",s.e],t.N,t.X)}}
A.e5.prototype={
$0(){return this.a},
$S:11}
A.e6.prototype={
$1(a){return t.I.a(a).e},
$S:5}
A.e7.prototype={
$2(a,b){A.S(a)
A.S(b)
return a<b?a:b},
$S:3}
A.e8.prototype={
$1(a){t.I.a(a)
return a.e+a.f},
$S:5}
A.e9.prototype={
$2(a,b){A.S(a)
A.S(b)
return a>b?a:b},
$S:3}
A.ed.prototype={
$1(a){var s,r,q,p=this.a,o=a
for(;;){s=p.length
if(!(o>=0&&o<s))return A.b(p,o)
r=p[o]
if(!(r!==o))break
if(!(r<s))return A.b(p,r)
q=p[r]
if(!(o>=0&&o<p.length))return A.b(p,o)
p[o]=q
o=q}return o},
$S:4}
A.ec.prototype={
$2(a,b){var s,r=this.a,q=r.$1(a),p=r.$1(b)
if(q!==p){r=p>q
s=r?p:q
r=r?q:p
B.a.n(this.b,s,r)}},
$S:20}
A.ee.prototype={
$1(a){var s=this.a,r=this.b
if(!(a<r.length))return A.b(r,a)
r=r[a].a[1]
if(!(r>=0&&r<s.length))return A.b(s,r)
r=s[r].c
return A.cE(r,A.B(r).c)},
$S:21}
A.ea.prototype={
$0(){var s,r,q,p,o,n,m,l,k,j=this,i=t.N,h=A.a2(i)
for(s=j.a,r=J.et(s),q=r.gq(s),p=j.b;q.k();){o=q.gl()
if(o>>>0!==o||o>=p.length)return A.b(p,o)
h.j(0,B.a.gap(p[o].a[2].split(":")))}i=A.a2(i)
for(q=r.gq(s),o=j.c;q.k();){n=q.gl()
if(n>>>0!==n||n>=p.length)return A.b(p,n)
n=p[n].a[1]
if(!(n>=0&&n<o.length))return A.b(o,n)
n=o[n].c
m=n.length
l=0
for(;l<n.length;n.length===m||(0,A.e)(n),++l)i.j(0,n[l])}k=A.W(i,i.$ti.c)
B.a.M(k,new A.e0(j.d))
i=t.S
q=r.S(s,new A.e1(p),i).T(0,new A.e2())
i=r.S(s,new A.e3(p),i).T(0,new A.e4())
h=h.a===1?h.gY(0):"mixed"
o=A.c([],t.t)
for(s=r.gq(s);s.k();){r=s.gl()
if(r>>>0!==r||r>=p.length)return A.b(p,r)
o.push(p[r].a[1])}B.a.J(o)
return new A.aa(q,i,h,k,o)},
$S:22}
A.e0.prototype={
$2(a,b){var s,r
A.C(a)
A.C(b)
s=this.a
r=s.i(0,a)
if(r==null)r=0
s=s.i(0,b)
return B.b.E(r,s==null?0:s)},
$S:23}
A.e1.prototype={
$1(a){var s
A.S(a)
s=this.a
if(!(a>=0&&a<s.length))return A.b(s,a)
return s[a].a[0]},
$S:4}
A.e2.prototype={
$2(a,b){A.S(a)
A.S(b)
return a<b?a:b},
$S:3}
A.e3.prototype={
$1(a){var s
A.S(a)
s=this.a
if(!(a>=0&&a<s.length))return A.b(s,a)
return s[a].a[3]},
$S:4}
A.e4.prototype={
$2(a,b){A.S(a)
A.S(b)
return a>b?a:b},
$S:3}
A.eb.prototype={
$2(a,b){var s,r,q=t.l
q.a(a)
q.a(b)
s=B.b.E(a.a,b.a)
if(s!==0)return s
r=B.b.E(a.b,b.b)
if(r!==0)return r
return B.b.E(B.a.a1(B.O,a.c),B.a.a1(B.O,b.c))},
$S:37}
A.dG.prototype={
$1(a){return a.d===B.h&&a.r==null&&A.jn(a,this.a)},
$S:6}
A.dJ.prototype={
$1(a){A.C(a)
return B.c.N(a,"line:")&&this.a.e.B(0,a)},
$S:1}
A.dK.prototype={
$1(a){return t.Z.a(a).c},
$S:25}
A.dM.prototype={
$2(a,b){var s=t.R
return B.b.E(s.a(a).a,s.a(b).a)},
$S:26}
A.dF.prototype={
$1(a){var s,r,q,p,o,n,m,l=this,k=l.a
k.n(0,a,1)
s=l.b
B.a.j(s,a)
for(r=l.c,q=r.i(0,a).w,p=q.length,o=0;o<q.length;q.length===p||(0,A.e)(q),++o){n=q[o]
if(n===a||!r.F(n))continue
if(k.i(0,n)===1){k=A.W(B.a.b5(s,B.a.a1(s,n)),t.N)
k.push(n)
return k}if(k.i(0,n)==null){m=l.$1(n)
if(m!=null)return m}}if(0>=s.length)return A.b(s,-1)
s.pop()
k.n(0,a,2)
return null},
$S:27}
A.eG.prototype={
t(){var s=this
return A.o(["title",s.a,"day",A.h5(s.b),"servings",s.c,"eat_at",A.bi(s.d),"cooks",s.e,"kitchen",s.f.t(),"dishes",s.r],t.N,t.X)}}
A.co.prototype={
ae(){return"FeastTaskKind."+this.b}}
A.K.prototype={}
A.H.prototype={
t(){return A.o(["oven",this.a,"shelf",this.b,"temp_c",this.c],t.N,t.X)},
H(a,b){if(b==null)return!1
return b instanceof A.H&&b.a===this.a&&b.b===this.b&&b.c===this.c},
gv(a){return A.aP(this.a,this.b,this.c,B.d)}}
A.a6.prototype={
t(){return A.o(["hob",this.a],t.N,t.X)},
H(a,b){if(b==null)return!1
return b instanceof A.a6&&b.a===this.a},
gv(a){return B.b.gv(this.a)}}
A.P.prototype={
gaV(){var s=this
return s.d===B.n&&s.r instanceof A.H&&s.w.length===0&&s.z==null&&!s.y.U(0,new A.d7())},
t(){var s,r=this,q=A.r(t.N,t.X)
q.n(0,"id",r.a)
q.n(0,"dish",r.b)
q.n(0,"label",r.c)
q.n(0,"kind",r.d.b)
q.n(0,"start",A.bi(r.e))
q.n(0,"minutes",r.f)
s=r.r
if(s!=null)q.n(0,"station",s.t())
s=r.w
if(s.length!==0)q.n(0,"after",s)
s=r.x
if(s!=null)q.n(0,"holds_minutes",s)
s=r.y
if(s.gC(s)){s=A.W(s,A.j(s).c)
B.a.J(s)
q.n(0,"sources",s)}s=r.z
if(s!=null)q.n(0,"timer",s.t())
return q}}
A.d7.prototype={
$1(a){A.C(a)
return B.c.N(a,"timer:")||B.c.N(a,"line:")},
$S:1}
A.cl.prototype={
t(){var s,r,q,p=A.c([],t.d)
for(s=this.a,r=s.length,q=0;q<s.length;s.length===r||(0,A.e)(s),++q)p.push(s[q].t())
return A.o(["tasks",p],t.N,t.X)}}
A.en.prototype={
$1(a){var s,r,q,p,o,n,m,l=this,k=l.a,j=a.b.a,i=k.i(0,j)
if(i!=null)return i
s=l.b
if(!s.j(0,j))return l.c.a
r=l.c.a
for(q=a.e,p=q.length,o=0;o<q.length;q.length===p||(0,A.e)(q),++o){n=q[o]
m=l.$1(n)
if(typeof m!=="number")return m.b4()
r=Math.min(r,m-n.d)}s.az(0,j)
k.n(0,j,r)
return r},
$S:10}
A.eg.prototype={
$1(a){return t.v.a(a).f},
$S:10}
A.ek.prototype={
$1(a){var s=this,r=s.a,q=a.b,p=q.a,o=r.i(0,p)
if(o!=null)return o
r.n(0,p,!1)
q=q.c===B.h&&q.f===B.k&&A.jo(q,s.b)&&B.a.a0(q.w,new A.el(s.c,s))
r.n(0,p,q)
return q},
$S:9}
A.el.prototype={
$1(a){var s=this.a.i(0,A.C(a))
return s==null||this.b.$1(s)},
$S:1}
A.eh.prototype={
$2(a,b){var s,r=t.v
r.a(a)
r.a(b)
s=B.b.E(b.f+b.d,a.f+a.d)
return s!==0?s:B.b.E(b.c,a.c)},
$S:7}
A.ei.prototype={
$0(){return this.a},
$S:31}
A.em.prototype={
$2(a,b){var s=this.a.i(0,A.h7(a))
if(s==null)s=B.aj
return!B.a.U(s,b.gbz())},
$S:32}
A.ef.prototype={
$1(a){var s
A:{if(a instanceof A.H){s=new A.H(a.a,a.b,this.a)
break A}if(a instanceof A.a6){s=a
break A}s=null}return s},
$S:33}
A.ej.prototype={
$1(a){return this.a.$2(t.U.a(a),this.b)},
$S:34}
A.J.prototype={
bA(a){var s,r
t.v.a(a)
s=this.f
r=a.f
return s<r+a.d&&r<s+this.d},
sb3(a){this.r=t.ar.a(a)}}
A.dN.prototype={
$1(a){A.C(a)
return B.c.N(a,"timer:")||B.c.N(a,"line:")},
$S:1}
A.dL.prototype={
$1(a){A.C(a)
return B.c.N(a,"line:")&&this.a.e.B(0,a)},
$S:1}
A.cm.prototype={
t(){var s,r,q,p,o,n,m=this,l=m.c,k=!1
if(isFinite(l))k=l===(l<0?Math.ceil(l):Math.floor(l))
if(k)l=B.e.a3(l)
k=t.N
s=A.r(k,t.f)
for(r=m.f,r=new A.aI(r,A.j(r).h("aI<1,2>")).gq(0),q=t.X;r.k();){p=r.d
o=p.a
n=p.b
s.n(0,o,A.o(["low_seconds",n.a,"high_seconds",n.b],k,q))}return A.o(["dish",m.a,"recipe_id",m.b,"servings",l,"recipe",m.d,"timers",s],k,q)}}
A.b3.prototype={
t(){return A.o(["id",this.a,"name",this.b,"shelves",this.c],t.N,t.X)}}
A.ck.prototype={
av(a){var s,r,q,p
for(s=this.a,r=s.length,q=0;q<r;++q){p=s[q]
if(p.a===a)return p}return null},
t(){var s,r,q,p,o,n,m=A.c([],t.d)
for(s=this.a,r=s.length,q=t.N,p=t.X,o=0;o<s.length;s.length===r||(0,A.e)(s),++o){n=s[o]
m.push(A.o(["id",n.a,"name",n.b,"shelves",n.c],q,p))}return A.o(["ovens",m,"hob_rings",this.b],q,p)}}
A.b4.prototype={
t(){return A.o(["low_seconds",this.a,"high_seconds",this.b],t.N,t.X)},
H(a,b){if(b==null)return!1
return b instanceof A.b4&&b.a===this.a&&b.b===this.b},
gv(a){return A.aP(this.a,this.b,B.d,B.d)}}
A.ak.prototype={
t(){var s,r=this,q=A.r(t.N,t.X)
q.n(0,"holds_minutes",r.a)
s=r.b
s=A.W(s,A.j(s).c)
B.a.J(s)
q.n(0,"sources",s)
if(r.c)q.n(0,"prep",!0)
s=r.d
if(s!=null)q.n(0,"temp_c",s)
return q}}
A.bt.prototype={
t(){return A.o(["id",this.a,"title",this.b],t.N,t.X)}}
A.cn.prototype={
ao(a){var s,r,q,p
for(s=this.d,r=s.length,q=0;q<r;++q){p=s[q]
if(p.a===a)return p}return null},
t(){var s,r,q,p,o,n,m,l,k=this,j=t.N,i=t.X,h=A.r(j,i)
h.n(0,"serve_at",A.bi(k.a))
h.n(0,"kitchen",k.b.t())
h.n(0,"cooks",k.c)
s=A.c([],t.d)
for(r=k.d,q=r.length,p=0;p<r.length;r.length===q||(0,A.e)(r),++p){o=r[p]
s.push(A.o(["id",o.a,"title",o.b],j,i))}h.n(0,"dishes",s)
s=k.e
if(s.gC(s)){s=A.W(s,A.j(s).c)
B.a.J(s)
h.n(0,"required_sources",s)}s=k.f
if(s.gC(s)){r=A.r(j,t.f)
q=s.gG()
q=A.W(q,A.j(q).h("h.E"))
B.a.J(q)
n=q.length
p=0
for(;p<q.length;q.length===n||(0,A.e)(q),++p){m=q[p]
l=s.i(0,m)
r.n(0,m,A.o(["low_seconds",l.a,"high_seconds",l.b],j,i))}h.n(0,"timers",r)}i=k.r
if(i.gC(i)){j=A.r(j,t.f)
s=i.gG()
s=A.W(s,A.j(s).h("h.E"))
B.a.J(s)
r=s.length
p=0
for(;p<s.length;s.length===r||(0,A.e)(s),++p){m=s[p]
j.n(0,m,i.i(0,m).t())}h.n(0,"holds",j)}return h}}
A.b5.prototype={
H(a,b){if(b==null)return!1
return b instanceof A.b5&&b.a===this.a&&b.b===this.b},
gv(a){return A.aP(this.a,this.b,B.d,B.d)}}
A.cq.prototype={
t(){var s,r,q,p,o,n,m=this,l=A.c([],t.o)
for(s=m.a,r=s.length,q=t.N,p=t.S,o=0;o<s.length;s.length===r||(0,A.e)(s),++o){n=s[o]
l.push(A.o(["shelves",n.a,"sheets",n.b],q,p))}return A.o(["ovens",l,"rings",A.o(["small",m.b,"medium",m.c,"large",m.d],q,p)],q,t.X)},
bB(){var s,r,q,p,o,n,m,l=this,k=A.c([],t.A)
for(s=l.a,r=A.ab(s,0,t.h),q=J.w(r.a),p=r.b,r=new A.q(q,p,A.j(r).h("q<1>"));r.k();){o=r.c
o=o>=0?new A.E(p+o,q.gl()):A.p(A.Q())
n=o.a
m=o.b
o=s.length===1?"oven":"oven-"+(n+1)
k.push(new A.b3(o,l.bf(n,m),m.a*m.b))}return new A.ck(k,l.b+l.c+l.d)},
bf(a,b){var s,r=this.a.length===1?"the oven":"oven "+(a+1),q=b.a,p=q===1?"shelf":"shelves",o=""+q+" "+p
p=b.b
if(p===1)return r+", "+o
s=""+p
return r+", "+o+", "+s+" baking sheets on each: "+q*p+" places, "+s+" to a shelf from the top"},
H(a,b){var s=this
if(b==null)return!1
return b instanceof A.cq&&b.b===s.b&&b.c===s.c&&b.d===s.d&&A.jC(b.a,s.a)},
gv(a){var s=this
return A.aP(A.eP(s.a),s.b,s.c,s.d)}}
A.er.prototype={
$1(a){var s,r,q,p,o,n,m,l,k,j,i,h
t.f.a(a)
s=a.i(0,"plan")
if(s==null)return A.o(["ok",!1,"error","input.plan: required"],t.N,t.X)
r=null
q=null
try{r=A.fp(a.i(0,"setup"))
q=A.hY(s)}catch(o){n=A.bm(o)
if(n instanceof A.G){p=n
return A.o(["ok",!1,"error",p.a],t.N,t.X)}else throw o}m=A.h9(r,q)
n=m.length
l=t.d
k=A.c([],l)
for(j=m.length,i=0;i<m.length;m.length===j||(0,A.e)(m),++i)k.push(m[i].t())
l=A.c([],l)
for(j=A.ha(r,q,m),h=j.length,i=0;i<j.length;j.length===h||(0,A.e)(j),++i)l.push(j[i].t())
return A.o(["ok",n===0,"violations",k,"clashes",l],t.N,t.X)},
$S:2}
A.eq.prototype={
$1(a){var s,r,q,p,o,n="breakdown"
t.f.a(a)
q=A.eF(a.i(0,"payload"))
s=null
try{s=A.eE(a.i(0,n),n)}catch(p){o=A.bm(p)
if(o instanceof A.G){r=o
return A.o(["problems",A.c(["It could not be read: "+r.a],t.s)],t.N,t.X)}else throw p}return A.o(["problems",A.jT(s,q.a,q.e)],t.N,t.X)},
$S:2}
A.ep.prototype={
$1(a){var s,r,q,p=t.N,o=t.L.a(B.Z.bq(B.f.a_(A.f1(A.o(["model","claude-opus-5-5","recipe",A.eF(t.f.a(a)).d,"schema_version",1],p,t.K)),null))),n=new A.cf()
t.ck.a(n)
s=new Uint32Array(A.fZ(A.c([1779033703,3144134277,1013904242,2773480762,1359893119,2600822924,528734635,1541459225],t.t)))
r=new Uint32Array(64)
q=new Uint8Array(64)
s=new A.cV(s,r,n,q,new Uint32Array(16))
s.r=o.length
s.aE(o)
s.bo()
return A.o(["key",A.h1(n.a.a)],p,t.X)},
$S:2}
A.es.prototype={
$1(a){var s,r,q,p,o,n,m
t.f.a(a)
s=a.i(0,"breakdowns")
if(!t.j.b(s))throw A.d(B.a9)
r=A.fp(a.i(0,"setup"))
q=A.c([],t.u)
for(p=A.ab(s,0,t.bJ),o=J.w(p.a),n=p.b,p=new A.q(o,n,A.j(p).h("q<1>"));p.k();){m=p.c
m=m>=0?new A.E(n+m,o.gl()):A.p(A.Q())
q.push(A.eE(m.b,"breakdowns["+m.a+"]"))}return A.hb(r,q)},
$S:2}
A.eo.prototype={
$1(a0){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c,b,a="inputs"
t.f.a(a0)
s=A.a5(a0.i(0,a),a)
r=A.i0(s.i(0,"kitchen"))
if(r==null)A.p(B.a5)
q=A.hV(A.T(s,"day",a))
if(q==null)A.p(B.a1)
p=A.T(s,"title",a)
o=A.hR(A.eS(q),A.eR(q),A.eQ(q))
n=A.aB(s,"servings",a)
m=A.fc(s,"eat_at",a)
l=A.aB(s,"cooks",a)
A.aB(s,"dishes",a)
k=a0.i(0,"payloads")
j=a0.i(0,"breakdowns")
i=t.j
if(!i.b(k)||!i.b(j))throw A.d(B.aa)
i=J.az(k)
h=J.az(j)
if(i.gp(k)!==h.gp(j))throw A.d(B.a7)
g=A.c([],t.cr)
for(i=i.gq(k);i.k();)g.push(A.eF(i.gl()))
i=A.c([],t.d)
for(h=h.gq(j),f=t.G,e=t.N,d=t.X;h.k();){c=h.gl()
if(f.b(c))i.push(A.eM(c,e,d))
else i.push(B.P)}b=A.k0(i,l,m,r,g)
p=A.jU(i,o,n,b,p)
return A.o(["setup",b.t(),"first_turn",p],e,d)},
$S:2}
A.dE.prototype={
$1(a){return this.a.$1(A.C(a))},
$S:0}
A.b2.prototype={
H(a,b){var s,r,q,p,o,n,m
if(b==null)return!1
if(b instanceof A.b2){s=this.a
r=b.a
q=s.length
p=r.length
if(q!==p)return!1
for(o=0,n=0;n<q;++n){m=s[n]
if(!(n<p))return A.b(r,n)
o|=m^r[n]}return o===0}return!1},
gv(a){return A.eP(this.a)},
m(a){return A.h1(this.a)}}
A.cf.prototype={$ibM:1}
A.cp.prototype={
aE(a){var s,r,q,p,o,n,m,l,k,j,i,h=this
t.L.a(a)
s=h.e
r=h.d
q=r.length
if(h.c==null)h.c=J.eC(B.j.gZ(r))
for(p=h.f,o=p.$flags|0,n=p.length,m=a.length,l=0;;s=0){k=s+m-l
if(k<q){B.j.aC(r,s,k,a,l)
h.e=k
return}B.j.aC(r,s,q,a,l)
l+=q-s
j=0
do{i=h.c.getUint32(j*4,!1)
o&2&&A.Z(p)
if(!(j<n))return A.b(p,j)
p[j]=i;++j}while(j<n)
h.bD(p)}},
bo(){var s,r,q,p,o,n,m,l=this
if(l.w)return
l.w=!0
s=l.r
if(s>1125899906842623)A.p(A.dk("Hashing is unsupported for messages with more than 2^53 bits."))
r=l.d.byteLength
r=((s+1+8+r-1&-r)>>>0)-s
q=new Uint8Array(r)
if(0>=r)return A.b(q,0)
q[0]=128
p=s*8
o=r-8
n=J.eC(B.j.gZ(q))
m=B.b.P(p,4294967296)
n.$flags&2&&A.Z(n,11)
n.setUint32(o,m,!1)
n.setUint32(o+4,p>>>0,!1)
l.aE(q)
s=l.a
r=l.b9()
if(s.a!=null)A.p(A.eV("add may only be called once."))
s.a=new A.b2(r)},
b9(){var s,r,q,p,o,n,m
if(B.v===$.hp())return J.hE(B.ao.gZ(this.y))
s=this.y
r=s.byteLength
q=new Uint8Array(r)
p=J.eC(B.j.gZ(q))
for(r=s.length,o=p.$flags|0,n=0;n<r;++n){m=s[n]
o&2&&A.Z(p,11)
p.setUint32(n*4,m,!1)}return q},
$ibM:1}
A.cW.prototype={
bD(a0){var s,r,q,p,o,n,m,l,k,j,i,h,g,f,e,d,c,b,a
for(s=this.z,r=a0.length,q=s.$flags|0,p=0;p<16;++p){if(!(p<r))return A.b(a0,p)
o=a0[p]
q&2&&A.Z(s)
s[p]=o}for(p=16;p<64;++p){r=s[p-2]
o=s[p-7]
n=s[p-15]
m=s[p-16]
q&2&&A.Z(s)
s[p]=((((r>>>17|r<<15)^(r>>>19|r<<13)^r>>>10)>>>0)+o>>>0)+((((n>>>7|n<<25)^(n>>>18|n<<14)^n>>>3)>>>0)+m>>>0)>>>0}r=this.y
q=r.length
if(0>=q)return A.b(r,0)
l=r[0]
if(1>=q)return A.b(r,1)
k=r[1]
if(2>=q)return A.b(r,2)
j=r[2]
if(3>=q)return A.b(r,3)
i=r[3]
if(4>=q)return A.b(r,4)
h=r[4]
if(5>=q)return A.b(r,5)
g=r[5]
if(6>=q)return A.b(r,6)
f=r[6]
if(7>=q)return A.b(r,7)
e=r[7]
for(d=l,p=0;p<64;++p,e=f,f=g,g=h,h=b,i=j,j=k,k=d,d=a){c=(e+(((h>>>6|h<<26)^(h>>>11|h<<21)^(h>>>25|h<<7))>>>0)>>>0)+(((h&g^~h&f)>>>0)+(B.ah[p]+s[p]>>>0)>>>0)>>>0
b=i+c>>>0
a=c+((((d>>>2|d<<30)^(d>>>13|d<<19)^(d>>>22|d<<10))>>>0)+((d&k^d&j^k&j)>>>0)>>>0)>>>0}r.$flags&2&&A.Z(r)
r[0]=d+l>>>0
r[1]=k+r[1]>>>0
r[2]=j+r[2]>>>0
r[3]=i+r[3]>>>0
r[4]=h+r[4]>>>0
r[5]=g+r[5]>>>0
r[6]=f+r[6]>>>0
r[7]=e+r[7]>>>0}}
A.cV.prototype={};(function aliases(){var s=J.as.prototype
s.b6=s.m})();(function installTearOffs(){var s=hunkHelpers._static_2,r=hunkHelpers._static_1,q=hunkHelpers._instance_1u,p=hunkHelpers.installStaticTearOff
s(J,"jf","i4",36)
r(A,"jP","j1",13)
s(A,"hc","jb",7)
q(A.J.prototype,"gbz","bA",9)
r(A,"k4","jZ",0)
r(A,"k3","jY",0)
r(A,"k2","jX",0)
r(A,"k5","k_",0)
r(A,"k1","jW",0)
p(A,"km",2,null,["$1$2","$2"],["hf",function(a,b){return A.hf(a,b,t.H)}],24,0)})();(function inheritance(){var s=hunkHelpers.mixin,r=hunkHelpers.inherit,q=hunkHelpers.inheritMany
r(A.k,null)
q(A.k,[A.eK,J.ct,A.bL,J.aC,A.h,A.bn,A.u,A.U,A.v,A.dg,A.aM,A.bC,A.bR,A.q,A.aF,A.ae,A.bo,A.aT,A.at,A.di,A.de,A.da,A.bA,A.aL,A.aJ,A.cx,A.ds,A.dw,A.ac,A.cR,A.du,A.bZ,A.cU,A.aU,A.L,A.cc,A.b1,A.dq,A.dx,A.ar,A.dl,A.cG,A.bN,A.dm,A.G,A.A,A.bI,A.bb,A.cg,A.cj,A.ci,A.n,A.aa,A.eG,A.K,A.P,A.cl,A.J,A.cm,A.b3,A.ck,A.b4,A.ak,A.bt,A.cn,A.b5,A.cq,A.b2,A.cf,A.cp])
q(J.ct,[J.cv,J.bx,J.by,J.b7,J.b9,J.aG,J.aH])
q(J.by,[J.as,J.m,A.aO,A.bE])
q(J.as,[J.cH,J.aR,J.am])
r(J.cu,A.bL)
r(J.d9,J.m)
q(J.aG,[J.bw,J.cw])
q(A.h,[A.au,A.l,A.aN,A.bQ,A.bv,A.aS,A.be])
q(A.au,[A.aD,A.c3])
r(A.bT,A.aD)
r(A.bS,A.c3)
r(A.ai,A.bS)
q(A.u,[A.aE,A.an,A.cS])
q(A.U,[A.cb,A.d2,A.cs,A.ca,A.cM,A.ew,A.ey,A.dc,A.d5,A.d6,A.dB,A.dX,A.dO,A.dQ,A.dR,A.dS,A.dU,A.dV,A.dz,A.dA,A.e6,A.e8,A.ed,A.ee,A.e1,A.e3,A.dG,A.dJ,A.dK,A.dF,A.d7,A.en,A.eg,A.ek,A.el,A.ef,A.ej,A.dN,A.dL,A.er,A.eq,A.ep,A.es,A.eo,A.dE])
q(A.cb,[A.d3,A.ex,A.db,A.dd,A.dr,A.dW,A.dT,A.e7,A.e9,A.ec,A.e0,A.e2,A.e4,A.eb,A.dM,A.eh,A.em])
q(A.v,[A.cD,A.bO,A.cy,A.cO,A.cK,A.cQ,A.bz,A.c8,A.af,A.bP,A.cN,A.ba,A.cd])
q(A.l,[A.V,A.aK,A.bB,A.aI])
r(A.bs,A.aN)
q(A.V,[A.M,A.cT])
r(A.br,A.bv)
q(A.ae,[A.av,A.bc])
q(A.av,[A.E,A.bW,A.bd])
r(A.bX,A.bc)
r(A.aj,A.bo)
q(A.at,[A.bp,A.bY])
r(A.bq,A.bp)
r(A.b6,A.cs)
r(A.bJ,A.bO)
q(A.cM,[A.cL,A.b0])
q(A.bE,[A.cF,A.ah])
r(A.bU,A.ah)
r(A.bV,A.bU)
r(A.bD,A.bV)
q(A.bD,[A.bF,A.bG,A.bH])
r(A.bf,A.cQ)
r(A.ad,A.bY)
r(A.cA,A.bz)
r(A.cz,A.cc)
q(A.b1,[A.cC,A.cB,A.cP])
r(A.dp,A.dq)
q(A.ca,[A.d4,A.dP,A.e5,A.ea,A.ei])
q(A.af,[A.bK,A.cr])
q(A.dl,[A.bu,A.z,A.co])
q(A.K,[A.H,A.a6])
r(A.cW,A.cp)
r(A.cV,A.cW)
s(A.c3,A.L)
s(A.bU,A.L)
s(A.bV,A.aF)})()
var v={G:typeof self!="undefined"?self:globalThis,typeUniverse:{eC:new Map(),tR:{},eT:{},tPV:{},sEA:[]},mangledGlobalNames:{a:"int",c4:"double",a0:"num",i:"String",y:"bool",bI:"Null",t:"List",k:"Object",X:"Map",a_:"JSObject"},mangledNames:{},types:["i(i)","y(i)","X<i,k?>(X<i,k?>)","a(a,a)","a(a)","a(P)","y(P)","a(J,J)","~(k?,k?)","y(J)","a(J)","P()","a(i?)","@(@)","a(i)","a(n)","a(+(a,n),+(a,n))","i(a)","i(P)","i(k?)","~(a,a)","aQ<i>(a)","aa()","a(i,i)","0^(0^,0^)<a0>","y(ak)","a(+(a,a),+(a,a))","t<i>?(i)","@(@,i)","0&()","~(@,@)","a()","y(K,J)","K(K)","y(K)","@(i)","a(@,@)","a(aa,aa)"],interceptorsByTag:null,leafTags:null,arrayRti:Symbol("$ti"),rttc:{"2;":(a,b)=>c=>c instanceof A.E&&a.b(c.a)&&b.b(c.b),"2;exact,minutes":(a,b)=>c=>c instanceof A.bW&&a.b(c.a)&&b.b(c.b),"2;exact,tasks":(a,b)=>c=>c instanceof A.bd&&a.b(c.a)&&b.b(c.b),"4;from,index,thing,to":a=>b=>b instanceof A.bX&&A.kn(a,b.a)}}
A.iN(v.typeUniverse,JSON.parse('{"am":"as","cH":"as","aR":"as","kw":"aO","cv":{"y":[],"I":[]},"bx":{"I":[]},"by":{"a_":[]},"as":{"a_":[]},"m":{"t":["1"],"l":["1"],"a_":[],"h":["1"]},"cu":{"bL":[]},"d9":{"m":["1"],"t":["1"],"l":["1"],"a_":[],"h":["1"]},"aC":{"x":["1"]},"aG":{"c4":[],"a0":[],"ag":["a0"]},"bw":{"c4":[],"a":[],"a0":[],"ag":["a0"],"I":[]},"cw":{"c4":[],"a0":[],"ag":["a0"],"I":[]},"aH":{"i":[],"ag":["i"],"df":[],"I":[]},"au":{"h":["2"]},"bn":{"x":["2"]},"aD":{"au":["1","2"],"h":["2"],"h.E":"2"},"bT":{"aD":["1","2"],"au":["1","2"],"l":["2"],"h":["2"],"h.E":"2"},"bS":{"L":["2"],"t":["2"],"au":["1","2"],"l":["2"],"h":["2"]},"ai":{"bS":["1","2"],"L":["2"],"t":["2"],"au":["1","2"],"l":["2"],"h":["2"],"L.E":"2","h.E":"2"},"aE":{"u":["3","4"],"X":["3","4"],"u.K":"3","u.V":"4"},"cD":{"v":[]},"l":{"h":["1"]},"V":{"l":["1"],"h":["1"]},"aM":{"x":["1"]},"aN":{"h":["2"],"h.E":"2"},"bs":{"aN":["1","2"],"l":["2"],"h":["2"],"h.E":"2"},"bC":{"x":["2"]},"M":{"V":["2"],"l":["2"],"h":["2"],"V.E":"2","h.E":"2"},"bQ":{"h":["1"],"h.E":"1"},"bR":{"x":["1"]},"bv":{"h":["+(a,1)"],"h.E":"+(a,1)"},"br":{"bv":["1"],"l":["+(a,1)"],"h":["+(a,1)"],"h.E":"+(a,1)"},"q":{"x":["+(a,1)"]},"E":{"av":[],"ae":[]},"bW":{"av":[],"ae":[]},"bd":{"av":[],"ae":[]},"bX":{"bc":[],"ae":[]},"bo":{"X":["1","2"]},"aj":{"bo":["1","2"],"X":["1","2"]},"aS":{"h":["1"],"h.E":"1"},"aT":{"x":["1"]},"bp":{"at":["1"],"aQ":["1"],"l":["1"],"h":["1"]},"bq":{"bp":["1"],"at":["1"],"aQ":["1"],"l":["1"],"h":["1"]},"cs":{"U":[],"al":[]},"b6":{"U":[],"al":[]},"bJ":{"v":[]},"cy":{"v":[]},"cO":{"v":[]},"U":{"al":[]},"ca":{"U":[],"al":[]},"cb":{"U":[],"al":[]},"cM":{"U":[],"al":[]},"cL":{"U":[],"al":[]},"b0":{"U":[],"al":[]},"cK":{"v":[]},"an":{"u":["1","2"],"fu":["1","2"],"X":["1","2"],"u.K":"1","u.V":"2"},"aK":{"l":["1"],"h":["1"],"h.E":"1"},"bA":{"x":["1"]},"bB":{"l":["1"],"h":["1"],"h.E":"1"},"aL":{"x":["1"]},"aI":{"l":["A<1,2>"],"h":["A<1,2>"],"h.E":"A<1,2>"},"aJ":{"x":["A<1,2>"]},"av":{"ae":[]},"bc":{"ae":[]},"cx":{"ip":[],"df":[]},"aO":{"a_":[],"I":[]},"bE":{"a_":[]},"cF":{"fl":[],"a_":[],"I":[]},"ah":{"b8":["1"],"a_":[]},"bD":{"L":["a"],"ah":["a"],"t":["a"],"b8":["a"],"l":["a"],"a_":[],"h":["a"],"aF":["a"]},"bF":{"L":["a"],"ah":["a"],"t":["a"],"b8":["a"],"l":["a"],"a_":[],"h":["a"],"aF":["a"],"I":[],"L.E":"a"},"bG":{"eW":[],"L":["a"],"ah":["a"],"t":["a"],"b8":["a"],"l":["a"],"a_":[],"h":["a"],"aF":["a"],"I":[],"L.E":"a"},"bH":{"eX":[],"L":["a"],"ah":["a"],"t":["a"],"b8":["a"],"l":["a"],"a_":[],"h":["a"],"aF":["a"],"I":[],"L.E":"a"},"cQ":{"v":[]},"bf":{"v":[]},"bZ":{"x":["1"]},"be":{"h":["1"],"h.E":"1"},"ad":{"at":["1"],"fv":["1"],"aQ":["1"],"l":["1"],"h":["1"]},"aU":{"x":["1"]},"u":{"X":["1","2"]},"at":{"aQ":["1"],"l":["1"],"h":["1"]},"bY":{"at":["1"],"aQ":["1"],"l":["1"],"h":["1"]},"cS":{"u":["i","@"],"X":["i","@"],"u.K":"i","u.V":"@"},"cT":{"V":["i"],"l":["i"],"h":["i"],"V.E":"i","h.E":"i"},"bz":{"v":[]},"cA":{"v":[]},"cz":{"cc":["k?","i"]},"cC":{"b1":["k?","i"]},"cB":{"b1":["i","k?"]},"cP":{"b1":["i","t<a>"]},"ar":{"ag":["ar"]},"a":{"a0":[],"ag":["a0"]},"t":{"l":["1"],"h":["1"]},"a0":{"ag":["a0"]},"aQ":{"l":["1"],"h":["1"]},"i":{"ag":["i"],"df":[]},"c8":{"v":[]},"bO":{"v":[]},"af":{"v":[]},"bK":{"v":[]},"cr":{"v":[]},"bP":{"v":[]},"cN":{"v":[]},"ba":{"v":[]},"cd":{"v":[]},"cG":{"v":[]},"bN":{"v":[]},"bb":{"ir":[]},"eX":{"t":["a"],"l":["a"],"h":["a"]},"iu":{"t":["a"],"l":["a"],"h":["a"]},"eW":{"t":["a"],"l":["a"],"h":["a"]},"H":{"K":[]},"a6":{"K":[]},"cf":{"bM":["b2"]},"cp":{"bM":["t<a>"]},"cW":{"bM":["t<a>"]},"cV":{"bM":["t<a>"]}}'))
A.iM(v.typeUniverse,JSON.parse('{"c3":2,"ah":1,"bY":1}'))
var u={a:'.kind: expected "hands" or "passive", got "'}
var t=(function rtii(){var s=A.ay
return{W:s("ag<@>"),k:s("ar"),O:s("l<@>"),c:s("v"),l:s("aa"),Z:s("ak"),B:s("b3"),U:s("K"),I:s("P"),C:s("b4"),z:s("n"),Y:s("al"),h:s("b5"),r:s("h<@>"),D:s("h<a>"),u:s("m<ci>"),cK:s("m<cj>"),E:s("m<aa>"),x:s("m<bt>"),V:s("m<ak>"),A:s("m<b3>"),cr:s("m<cm>"),p:s("m<K>"),w:s("m<P>"),cv:s("m<n>"),e:s("m<b5>"),o:s("m<X<i,a>>"),d:s("m<X<i,k?>>"),J:s("m<k>"),ao:s("m<+(a,a)>"),cb:s("m<+from,index,thing,to(a,a,i,a)>"),s:s("m<i>"),n:s("m<J>"),b:s("m<@>"),t:s("m<a>"),T:s("bx"),m:s("a_"),M:s("am"),da:s("b8<@>"),aG:s("t<P>"),cR:s("t<J>"),j:s("t<@>"),L:s("t<a>"),G:s("X<@,@>"),f:s("X<i,k?>"),q:s("M<P,a>"),a:s("M<J,a>"),P:s("bI"),K:s("k"),cY:s("kx"),F:s("+()"),aI:s("+(i,y)"),ad:s("+(a,n)"),R:s("+(a,a)"),ck:s("bM<b2>"),N:s("i"),bW:s("I"),cB:s("aR"),Q:s("bQ<K>"),v:s("J"),y:s("y"),_:s("y(K)"),i:s("c4"),bJ:s("@"),S:s("a"),d2:s("a(P)"),d3:s("a(J)"),ar:s("K?"),bc:s("fq<bI>?"),aQ:s("a_?"),aL:s("t<@>?"),X:s("k?"),cg:s("+exact,minutes(y,a)?"),aD:s("i?"),g:s("cU?"),cG:s("y?"),dd:s("c4?"),a3:s("a?"),ae:s("a0?"),H:s("a0"),cQ:s("~(i,@)")}})();(function constants(){var s=hunkHelpers.makeConstList
B.ac=J.ct.prototype
B.a=J.m.prototype
B.b=J.bw.prototype
B.e=J.aG.prototype
B.c=J.aH.prototype
B.ad=J.am.prototype
B.ae=J.by.prototype
B.an=A.bF.prototype
B.ao=A.bG.prototype
B.j=A.bH.prototype
B.Q=J.cH.prototype
B.t=J.aR.prototype
B.u=new A.b6(A.km(),A.ay("b6<a>"))
B.v=new A.cg()
B.R=new A.cg()
B.w=function getTagFallback(o) {
  var s = Object.prototype.toString.call(o);
  return s.substring(8, s.length - 1);
}
B.S=function() {
  var toStringFunction = Object.prototype.toString;
  function getTag(o) {
    var s = toStringFunction.call(o);
    return s.substring(8, s.length - 1);
  }
  function getUnknownTag(object, tag) {
    if (/^HTML[A-Z].*Element$/.test(tag)) {
      var name = toStringFunction.call(object);
      if (name == "[object Object]") return null;
      return "HTMLElement";
    }
  }
  function getUnknownTagGenericBrowser(object, tag) {
    if (object instanceof HTMLElement) return "HTMLElement";
    return getUnknownTag(object, tag);
  }
  function prototypeForTag(tag) {
    if (typeof window == "undefined") return null;
    if (typeof window[tag] == "undefined") return null;
    var constructor = window[tag];
    if (typeof constructor != "function") return null;
    return constructor.prototype;
  }
  function discriminator(tag) { return null; }
  var isBrowser = typeof HTMLElement == "function";
  return {
    getTag: getTag,
    getUnknownTag: isBrowser ? getUnknownTagGenericBrowser : getUnknownTag,
    prototypeForTag: prototypeForTag,
    discriminator: discriminator };
}
B.X=function(getTagFallback) {
  return function(hooks) {
    if (typeof navigator != "object") return hooks;
    var userAgent = navigator.userAgent;
    if (typeof userAgent != "string") return hooks;
    if (userAgent.indexOf("DumpRenderTree") >= 0) return hooks;
    if (userAgent.indexOf("Chrome") >= 0) {
      function confirm(p) {
        return typeof window == "object" && window[p] && window[p].name == p;
      }
      if (confirm("Window") && confirm("HTMLElement")) return hooks;
    }
    hooks.getTag = getTagFallback;
  };
}
B.T=function(hooks) {
  if (typeof dartExperimentalFixupGetTag != "function") return hooks;
  hooks.getTag = dartExperimentalFixupGetTag(hooks.getTag);
}
B.W=function(hooks) {
  if (typeof navigator != "object") return hooks;
  var userAgent = navigator.userAgent;
  if (typeof userAgent != "string") return hooks;
  if (userAgent.indexOf("Firefox") == -1) return hooks;
  var getTag = hooks.getTag;
  var quickMap = {
    "BeforeUnloadEvent": "Event",
    "DataTransfer": "Clipboard",
    "GeoGeolocation": "Geolocation",
    "Location": "!Location",
    "WorkerMessageEvent": "MessageEvent",
    "XMLDocument": "!Document"};
  function getTagFirefox(o) {
    var tag = getTag(o);
    return quickMap[tag] || tag;
  }
  hooks.getTag = getTagFirefox;
}
B.V=function(hooks) {
  if (typeof navigator != "object") return hooks;
  var userAgent = navigator.userAgent;
  if (typeof userAgent != "string") return hooks;
  if (userAgent.indexOf("Trident/") == -1) return hooks;
  var getTag = hooks.getTag;
  var quickMap = {
    "BeforeUnloadEvent": "Event",
    "DataTransfer": "Clipboard",
    "HTMLDDElement": "HTMLElement",
    "HTMLDTElement": "HTMLElement",
    "HTMLPhraseElement": "HTMLElement",
    "Position": "Geoposition"
  };
  function getTagIE(o) {
    var tag = getTag(o);
    var newTag = quickMap[tag];
    if (newTag) return newTag;
    if (tag == "Object") {
      if (window.DataView && (o instanceof window.DataView)) return "DataView";
    }
    return tag;
  }
  function prototypeForTagIE(tag) {
    var constructor = window[tag];
    if (constructor == null) return null;
    return constructor.prototype;
  }
  hooks.getTag = getTagIE;
  hooks.prototypeForTag = prototypeForTagIE;
}
B.U=function(hooks) {
  var getTag = hooks.getTag;
  var prototypeForTag = hooks.prototypeForTag;
  function getTagFixed(o) {
    var tag = getTag(o);
    if (tag == "Document") {
      if (!!o.xmlVersion) return "!Document";
      return "!HTMLDocument";
    }
    return tag;
  }
  function prototypeForTagFixed(tag) {
    if (tag == "Document") return null;
    return prototypeForTag(tag);
  }
  hooks.getTag = getTagFixed;
  hooks.prototypeForTag = prototypeForTagFixed;
}
B.x=function(hooks) { return hooks; }

B.f=new A.cz()
B.Y=new A.cG()
B.d=new A.dg()
B.Z=new A.cP()
B.i=new A.bu(0,"oven")
B.a_=new A.bu(1,"hob")
B.k=new A.bu(2,"none")
B.y=new A.z(0,"duplicateId")
B.z=new A.z(1,"unknownDish")
B.l=new A.z(10,"waitsTooLong")
B.A=new A.z(11,"offHeatTooLong")
B.B=new A.z(12,"dryPrepAfterHeat")
B.C=new A.z(13,"ovenTwoTemperatures")
B.D=new A.z(14,"stationDoubleBooked")
B.E=new A.z(15,"tooManyHands")
B.F=new A.z(16,"taskUnsourced")
B.G=new A.z(17,"notCovered")
B.H=new A.z(18,"timerCutShort")
B.I=new A.z(2,"dishWithoutTasks")
B.r=new A.z(3,"unknownDependency")
B.J=new A.z(4,"dependencyCycle")
B.m=new A.z(5,"unknownStation")
B.K=new A.z(6,"beforeTheDay")
B.L=new A.z(7,"notReadyByServing")
B.M=new A.z(8,"startsTooEarly")
B.N=new A.z(9,"holdLoosened")
B.h=new A.co(0,"hands")
B.n=new A.co(1,"passive")
B.a0=new A.G("payload.timers: a map",null)
B.a1=new A.G("inputs.day: a date",null)
B.a2=new A.G("payload.recipe.required_sources: a list",null)
B.a3=new A.G("payload.recipe: required",null)
B.a4=new A.G("payload.dish: required",null)
B.a5=new A.G("inputs.kitchen: unreadable",null)
B.a6=new A.G("payload.servings: a positive number",null)
B.a7=new A.G("one breakdown a payload",null)
B.a8=new A.G("payload: expected an object",null)
B.a9=new A.G("breakdowns: a list",null)
B.aa=new A.G("payloads and breakdowns: lists",null)
B.ab=new A.a6(1)
B.af=new A.cB(null)
B.ag=new A.cC(null)
B.ah=s([1116352408,1899447441,3049323471,3921009573,961987163,1508970993,2453635748,2870763221,3624381080,310598401,607225278,1426881987,1925078388,2162078206,2614888103,3248222580,3835390401,4022224774,264347078,604807628,770255983,1249150122,1555081692,1996064986,2554220882,2821834349,2952996808,3210313671,3336571891,3584528711,113926993,338241895,666307205,773529912,1294757372,1396182291,1695183700,1986661051,2177026350,2456956037,2730485921,2820302411,3259730800,3345764771,3516065817,3600352804,4094571909,275423344,430227734,506948616,659060556,883997877,958139571,1322822218,1537002063,1747873779,1955562222,2024104815,2227730452,2361852424,2428436474,2756734187,3204031479,3329325298],t.t)
B.O=s(["oven","hob","hands","timing","mixed"],t.s)
B.ai=s([],t.w)
B.o=s([],t.s)
B.aj=s([],t.n)
B.ak=s([],A.ay("m<k?>"))
B.p={}
B.am=new A.aj(B.p,[],A.ay("aj<i,ak>"))
B.al=new A.aj(B.p,[],A.ay("aj<i,b4>"))
B.P=new A.aj(B.p,[],A.ay("aj<i,k?>"))
B.q=new A.bq(B.p,0,A.ay("bq<i>"))
B.ap=A.c7("kr")
B.aq=A.c7("fl")
B.ar=A.c7("k")
B.as=A.c7("iu")
B.at=A.c7("eW")
B.au=A.c7("eX")})();(function staticFields(){$.dn=null
$.a4=A.c([],t.J)
$.fy=null
$.fj=null
$.fi=null
$.hd=null
$.h8=null
$.hi=null
$.e_=null
$.ez=null
$.f9=null
$.dt=A.c([],A.ay("m<t<k>?>"))})();(function lazyInitializers(){var s=hunkHelpers.lazyFinal
s($,"kt","hn",()=>A.eu("_$dart_dartClosure"))
s($,"ks","fd",()=>A.eu("_$dart_dartClosure_dartJSInterop"))
s($,"kK","hB",()=>A.c([new J.cu()],A.ay("m<bL>")))
s($,"ky","hq",()=>A.ap(A.dj({
toString:function(){return"$receiver$"}})))
s($,"kz","hr",()=>A.ap(A.dj({$method$:null,
toString:function(){return"$receiver$"}})))
s($,"kA","hs",()=>A.ap(A.dj(null)))
s($,"kB","ht",()=>A.ap(function(){var $argumentsExpr$="$arguments$"
try{null.$method$($argumentsExpr$)}catch(r){return r.message}}()))
s($,"kE","hw",()=>A.ap(A.dj(void 0)))
s($,"kF","hx",()=>A.ap(function(){var $argumentsExpr$="$arguments$"
try{(void 0).$method$($argumentsExpr$)}catch(r){return r.message}}()))
s($,"kD","hv",()=>A.ap(A.fF(null)))
s($,"kC","hu",()=>A.ap(function(){try{null.$method$}catch(r){return r.message}}()))
s($,"kH","hz",()=>A.ap(A.fF(void 0)))
s($,"kG","hy",()=>A.ap(function(){try{(void 0).$method$}catch(r){return r.message}}()))
s($,"ku","ho",()=>A.fC("^([+-]?\\d{4,6})-?(\\d\\d)-?(\\d\\d)(?:[ T](\\d\\d)(?::?(\\d\\d)(?::?(\\d\\d)(?:[.,](\\d+))?)?)?( ?[zZ]| ?([-+])(\\d\\d)(?::?(\\d\\d))?)?)?$"))
s($,"kJ","d_",()=>A.hg(B.ar))
s($,"kv","hp",()=>J.hD(B.an.gZ(A.ie(A.fZ(A.c([1],t.t)))),0,null).getInt8(0)===1?B.R:B.v)
s($,"kI","hA",()=>A.fC("^([01]?\\d|2[0-3]):([0-5]\\d)$"))})();(function nativeSupport(){!function(){var s=function(a){var m={}
m[a]=1
return Object.keys(hunkHelpers.convertToFastObject(m))[0]}
v.getIsolateTag=function(a){return s("___dart_"+a+v.isolateTag)}
var r="___dart_isolate_tags_"
var q=Object[r]||(Object[r]=Object.create(null))
var p="_ZxYxX"
for(var o=0;;o++){var n=s(p+"_"+o+"_")
if(!(n in q)){q[n]=1
v.isolateTag=n
break}}v.dispatchPropertyName=v.getIsolateTag("dispatch_record")}()
hunkHelpers.setOrUpdateInterceptorsByTag({ArrayBuffer:A.aO,SharedArrayBuffer:A.aO,ArrayBufferView:A.bE,DataView:A.cF,Uint16Array:A.bF,Uint32Array:A.bG,Uint8Array:A.bH})
hunkHelpers.setOrUpdateLeafTags({ArrayBuffer:true,SharedArrayBuffer:true,ArrayBufferView:false,DataView:true,Uint16Array:true,Uint32Array:true,Uint8Array:false})
A.ah.$nativeSuperclassTag="ArrayBufferView"
A.bU.$nativeSuperclassTag="ArrayBufferView"
A.bV.$nativeSuperclassTag="ArrayBufferView"
A.bD.$nativeSuperclassTag="ArrayBufferView"})()
Function.prototype.$0=function(){return this()}
Function.prototype.$1=function(a){return this(a)}
Function.prototype.$2=function(a,b){return this(a,b)}
Function.prototype.$3=function(a,b,c){return this(a,b,c)}
Function.prototype.$4=function(a,b,c,d){return this(a,b,c,d)}
Function.prototype.$1$1=function(a){return this(a)}
Function.prototype.$1$0=function(){return this()}
Function.prototype.$2$0=function(){return this()}
convertAllToFastObject(w)
convertToFastObject($);(function(a){if(typeof document==="undefined"){a(null)
return}if(typeof document.currentScript!="undefined"){a(document.currentScript)
return}var s=document.scripts
function onLoad(b){for(var q=0;q<s.length;++q){s[q].removeEventListener("load",onLoad,false)}a(b.target)}for(var r=0;r<s.length;++r){s[r].addEventListener("load",onLoad,false)}})(function(a){v.currentScript=a
var s=A.kk
if(typeof dartMainRunner==="function"){dartMainRunner(s,[])}else{s([])}})})()