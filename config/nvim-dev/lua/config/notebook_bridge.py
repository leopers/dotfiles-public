import copy
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys
import tempfile
import uuid

import nbformat

MARK = re.compile(r'^# %% \[(code|markdown|raw)\](?: @([A-Za-z0-9_-]{1,64}))?$')

def ident():
    return uuid.uuid4().hex[:16]

def source(cell):
    value=cell.get('source','')
    return ''.join(value) if isinstance(value,list) else value

def empty():
    return {'nbformat':4,'nbformat_minor':5,'metadata':{},
            'cells':[]}

def read(path):
    if not path.exists():
        return empty(), None
    data=path.read_bytes()
    nb=json.loads(data)
    if nb.get('nbformat')!=4 or not isinstance(nb.get('cells'),list):
        raise ValueError('Only nbformat 4 notebooks are supported.')
    lang=(nb.get('metadata',{}).get('kernelspec',{}).get('language')
          or nb.get('metadata',{}).get('language_info',{}).get('name') or 'python')
    if lang.lower()!='python':
        raise ValueError('Only Python notebooks are supported by this editor.')
    return nb,hashlib.sha256(data).hexdigest()

def encode(nb):
    lines=[]; ids=[]
    for c in nb['cells']:
        kind=c['cell_type']
        if kind not in ('code','markdown','raw'):
            raise ValueError('Unsupported cell type: '+kind)
        key=c.get('id')
        if not isinstance(key,str) or not re.fullmatch(r'[A-Za-z0-9_-]{1,64}',key) or key in ids:
            key=ident()
        ids.append(key)
        lines.append(f'# %% [{kind}] @{key}')
        for line in source(c).split('\n'):
            if kind=='code':
                if MARK.fullmatch(line):
                    raise ValueError('Code contains a reserved notebook cell delimiter. Open in JupyterLab instead.')
                lines.append(line)
            else:
                lines.append('# '+line)
    if not lines:
        lines=['# %% [code] @'+ident(),'']
    return lines,ids

def parse(lines):
    result=[]; current=None; seen=set()
    for i,line in enumerate(lines):
        match=MARK.fullmatch(line)
        if match:
            kind,key=match.groups()
            key=key or ident()
            if key in seen: raise ValueError('Duplicate cell ID. Use Notebook: Insert cell rather than duplicating its header.')
            seen.add(key)
            current={'kind':kind,'id':key,'header':i,'lines':[]}
            result.append(current)
        elif current is None:
            raise ValueError('Every line must belong to a notebook cell. Keep the first cell header.')
        elif current['kind']=='code':
            current['lines'].append(line)
        elif line.startswith('# '):
            current['lines'].append(line[2:])
        elif line=='#' or line=='':
            current['lines'].append('')
        else:
            raise ValueError(f'Line {i+1}: Markdown/raw content must start with "# ".')
    for cell in result:
        cell['source']='\n'.join(cell.pop('lines'))
    return result

def write(path, req):
    nb,digest=read(path)
    if digest!=req['digest']:
        raise ValueError('Notebook changed on disk. Save your edits elsewhere, then reopen the notebook.')
    if len(req['ids'])!=len(nb['cells']):
        raise ValueError('Notebook cell identity mismatch. Reopen the notebook.')
    old=dict(zip(req['ids'],nb['cells']))
    parsed=parse(req['lines'])
    if not parsed: raise ValueError('Keep at least one notebook cell.')
    cells=[]; changes=[]; output_count=0
    for p in parsed:
        key,kind,text=p['id'],p['kind'],p['source']
        original=old.get(key)
        if original is not None and original.get('cell_type')==kind:
            c=copy.deepcopy(original)
            if source(c)!=text:
                c['source']=text
                if kind=='code':
                    c['outputs']=[];c['execution_count']=None
        else:
            c={'cell_type':kind,'metadata':{},'source':text}
            if kind=='code': c.update(outputs=[],execution_count=None)
        if nb['nbformat_minor']>=5: c['id']=key
        if kind=='code' and key in req.get('outputs',{}):
            out=req['outputs'][key]
            if out.get('source')==text:
                c['outputs']=out['outputs'];c['execution_count']=out['execution_count']
                output_count+=1
        cells.append(c)
        changes.append({'row':p['header'],'line':f'# %% [{kind}] @{key}'})
    nb['cells']=cells
    nbformat.validate(nbformat.from_dict(nb))
    content=(json.dumps(nb,ensure_ascii=False,indent=1)+'\n').encode()
    # Do not rewrite an unchanged notebook.
    if path.exists() and json.loads(path.read_bytes())==nb:
        return {'digest':digest,'ids':[p['id'] for p in parsed],'headers':changes,'saved':output_count}
    if path.is_symlink(): raise ValueError('Refusing to replace a symlink. Open its real path.')
    mode=stat.S_IMODE(path.stat().st_mode) if path.exists() else 0o600
    fd,tmp=tempfile.mkstemp(prefix='.nvim-notebook-',dir=path.parent)
    try:
        with os.fdopen(fd,'wb') as f:
            os.fchmod(f.fileno(),mode);f.write(content);f.flush();os.fsync(f.fileno())
        # Check again immediately before atomic replacement.
        if read(path)[1]!=digest: raise ValueError('Notebook changed during save. Reopen it.')
        os.replace(tmp,path)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)
    return {'digest':hashlib.sha256(content).hexdigest(),'ids':[p['id'] for p in parsed],
            'headers':changes,'saved':output_count}

def main():
    op,path=sys.argv[1:3]
    path=Path(path)
    if op=='read':
        nb,digest=read(path)
        lines,ids=encode(nb)
        result={'lines':lines,'ids':ids,'digest':digest,
                'kernel':nb.get('metadata',{}).get('kernelspec',{}).get('name','')}
    elif op=='write':
        result=write(path,json.load(sys.stdin))
    else: raise ValueError('Unknown notebook operation.')
    print(json.dumps(result,ensure_ascii=True))

if __name__=='__main__':
    try: main()
    except Exception as e:
        print(str(e),file=sys.stderr);sys.exit(1)
