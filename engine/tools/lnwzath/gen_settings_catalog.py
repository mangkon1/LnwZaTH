#!/usr/bin/env python3
# LnwZaTH: regenerates LnwZaTH.settings-catalog.txt from the engine sources.
# Run from the repository root: python engine/tools/lnwzath/gen_settings_catalog.py
import re
src=open('engine/crates/larp-game/src/settings.rs',encoding='utf-8').read()
consts={'SWITCH':['off','on'],'QUALITY':['low','medium','high','ultra']}
start=src.index('pub const SETTINGS: &[Setting] = &[')
end=src.index('\n];',start)
body=src[start:end]+'\n'
out=[]
def choices(txt):
    txt=txt.strip()
    if txt in consts: return consts[txt]
    return re.findall(r'c\("([^"]*)"',txt)
# Setting blocks
i=0
items=[]
for m in re.finditer(r'Setting \{(.*?)\n    \},|untested\((.*?)\),\n',body,re.S):
    if m.group(1):
        b=m.group(1)
        key=re.search(r'key: "([^"]+)"',b).group(1)
        page=re.search(r'page: Page::(\w+)',b).group(1)
        label=re.search(r'label: "([^"]+)"',b).group(1)
        about=re.search(r'about: "((?:[^"\\]|\\.)*)"',b).group(1)
        cm=re.search(r'choices: (&\[.*?\]|[A-Z_]+),\n',b,re.S)
        ch=choices(cm.group(1)) if cm else []
        env=re.search(r'env: Some\("([^"]+)"\)',b)
        items.append(('picture' if page=='Picture' else 'untested',key,label,ch,about,env.group(1) if env else ''))
    else:
        a=m.group(2)
        strs=re.findall(r'"((?:[^"\\]|\\.)*)"',a)
        key,label,about=strs[0],strs[1],strs[2]
        rest=a.split(',')
        # choices argument: either NAME or &[...]
        cm=re.search(r'Kind::\w+,\s*(&\[.*?\]|[A-Z_]+),\s*When',a,re.S)
        ch=choices(cm.group(1)) if cm else []
        items.append(('untested',key,label,ch,about,''))
for s,k,l,ch,ab,env in items:
    ab=ab.replace('|','/').replace('\\"','"')
    out.append('|'.join([s,k,l,','.join(ch),env,ab]))
out.append('layer|pipeline_cache_dir|Pipeline cache folder||LARP_PIPELINE_CACHE_DIR|Where compiled pipelines are kept (a folder path); default = the cache folder.')
out.append('layer|keep_graphics_pipelines|Keep graphics pipelines in RAM|off,on|LARP_KEEP_GRAPHICS_PIPELINES|Only for PCs with 64 GB of RAM or more.')
hdr=['; LnwZaTH settings catalog: the options of data\\<title id>\\settings.ini, generated from',
     '; engine/crates/larp-game/src/settings.rs (SETTINGS) and the [layer] keys of settings/file.rs.',
     '; section|key|label|values (comma separated; empty = free text)|env var that overrides it|about',
     '; Every key also accepts "default" (the game\'s own value). Keys not listed here are still editable (Advanced tab).']
open('LnwZaTH.settings-catalog.txt','w',encoding='utf-8',newline='\r\n').write('\n'.join(hdr+out)+'\n')
print(len(items))
