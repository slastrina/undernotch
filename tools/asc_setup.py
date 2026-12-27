#!/usr/bin/python3
"""App Store Connect for Undernotch, from store/listing.json. Safe to run again: it updates what exists.
It never submits anything for review. Same shape as Puzzle Pickle's tools/asc_setup.py.

  ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_KEY_PATH=… tools/asc_setup.py [bundle] [profile] [text] [age] [price] [shots] [ready]
  (default: text age price shots)

ASC_JSON=<file with key_id, issuer_id and key> works in place of the three.
"""
import base64
import hashlib, json, os, sys, time, urllib.error, urllib.request, glob
import jwt
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); L = json.load(open(ROOT + '/store/listing.json')); B = 'https://api.appstoreconnect.apple.com'
if os.environ.get('ASC_JSON'):
    _j = json.load(open(os.path.expanduser(os.environ['ASC_JSON']))); os.environ['ASC_KEY_ID'] = _j['key_id']; os.environ['ASC_ISSUER_ID'] = _j['issuer_id']; KEY = _j['key']
else: KEY = open(os.path.expanduser(os.environ['ASC_KEY_PATH'])).read(); tok = [None, 0]
def token():
    if time.time() > tok[1] - 120: tok[1] = int(time.time()) + 1100; tok[0] = jwt.encode({'iss': os.environ['ASC_ISSUER_ID'], 'exp': tok[1], 'aud': 'appstoreconnect-v1'}, KEY, algorithm='ES256', headers={'kid': os.environ['ASC_KEY_ID']})
    return tok[0]
def api(m, path, body=None, ok=()):
    r = urllib.request.Request(path if path.startswith('http') else B + path, method=m, data=json.dumps(body).encode() if body else None, headers={'Authorization': 'Bearer ' + token(), 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(r, timeout=60) as f: t = f.read(); return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        d = json.loads(e.read() or b'{}'); msg = '; '.join(x.get('detail', '') for x in d.get('errors', []))
        if e.code in ok: return {'error': msg}
        sys.exit(f'{m} {path}: {e.code} {msg}')
def rel(**k): return {n: {'data': ([{'type': t, 'id': i} for t, i in v] if isinstance(v, list) else {'type': v[0], 'id': v[1]})} for n, v in k.items()}
def make(t, attrs, ver='v1', **r): return api('POST', f'/{ver}/{t}', {'data': {'type': t, 'attributes': attrs, 'relationships': rel(**r)}})['data']
def patch(t, i, attrs=None, ver='v1', **r): return api('PATCH', f'/{ver}/{t}/{i}', {'data': {'type': t, 'id': i, **({'attributes': attrs} if attrs else {}), **({'relationships': rel(**r)} if r else {})}})
def upload(kind, path, extra=None, **r):
    """Apple's three steps: reserve, send the parts, confirm"""
    data = open(path, 'rb').read(); d = make(kind, {'fileName': os.path.basename(path), 'fileSize': len(data), **(extra or {})}, **r)
    for o in d['attributes']['uploadOperations']:
        q = urllib.request.Request(o['url'], method=o['method'], data=data[o['offset']:o['offset'] + o['length']], headers={h['name']: h['value'] for h in o['requestHeaders']}); urllib.request.urlopen(q, timeout=300).read()
    a = {'uploaded': True}
    if kind in ('appScreenshots', 'appPreviews', 'inAppPurchaseAppStoreReviewScreenshots'): a['sourceFileChecksum'] = hashlib.md5(data).hexdigest()
    patch(kind, d['id'], a); print('  sent', os.path.basename(path)); return d['id']
tok = [None, 0]
BUNDLE = 'com.iokig.undernotch'; A, U = L['apple'], L['urls']; _app = []
def app():
    if not _app:
        d = [x for x in api('GET', f'/v1/apps?filter[bundleId]={BUNDLE}')['data'] if x['attributes']['bundleId'] == BUNDLE]
        if not d: sys.exit('No app record yet: create it in App Store Connect (My Apps, +)')
        _app.append(d[0]['id'])
    return _app[0]
def version(): return api('GET', f'/v1/apps/{app()}/appStoreVersions?filter[platform]=MAC_OS&limit=1')['data'][0]
def bundle_id():
    d = [x for x in api('GET', f'/v1/bundleIds?filter[identifier]={BUNDLE}&limit=200')['data'] if x['attributes']['identifier'] == BUNDLE]
    return d[0]['id'] if d else make('bundleIds', {'identifier': BUNDLE, 'name': 'Undernotch', 'platform': 'MAC_OS'})['id']
def bundle(): print('bundle id', bundle_id())
def profile():
    """The Mac App Store profile, for the 3rd Party Mac Developer Application certificate that is in this keychain"""
    import subprocess
    pem = subprocess.run(['security', 'find-certificate', '-a', '-c', '3rd Party Mac Developer Application', '-p'], capture_output=True, text=True).stdout
    mine = [''.join(p.split('-----END')[0].split()) for p in pem.split('-----BEGIN CERTIFICATE-----')[1:]]
    c = [x['id'] for x in api('GET', '/v1/certificates?limit=200')['data'] if (x['attributes'].get('certificateContent') or '') in mine]
    if not c: sys.exit('The store certificate in this keychain is not on the account')
    name = 'Undernotch Mac App Store'
    for p in api('GET', '/v1/profiles?limit=200')['data']:
        if p['attributes']['name'] == name and p['attributes']['profileState'] == 'ACTIVE': break
    else: p = make('profiles', {'name': name, 'profileType': 'MAC_APP_STORE'}, bundleId=('bundleIds', bundle_id()), certificates=[('certificates', c[0])])
    open(ROOT + '/Resources/appstore.provisionprofile', 'wb').write(base64.b64decode(p['attributes']['profileContent'])); print('profile saved, expires', p['attributes']['expirationDate'][:10])

def text():
    v = version(); patch('appStoreVersions', v['id'], {'copyright': '2026 iokig', 'releaseType': 'MANUAL', 'versionString': '1.0.0'})
    loc = api('GET', f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")['data'][0]
    patch('appStoreVersionLocalizations', loc['id'], {'description': A['description'], 'keywords': A['keywords'], 'promotionalText': A['promo'], 'marketingUrl': U['marketing'], 'supportUrl': U['support']})
    info = api('GET', f'/v1/apps/{app()}/appInfos')['data'][0]; il = api('GET', f"/v1/appInfos/{info['id']}/appInfoLocalizations")['data'][0]
    patch('appInfoLocalizations', il['id'], {'name': A['name'], 'subtitle': A['subtitle'], 'privacyPolicyUrl': U['privacy']})
    patch('appInfos', info['id'], None, primaryCategory=('appCategories', 'UTILITIES'), secondaryCategory=('appCategories', 'PRODUCTIVITY'))
    patch('apps', app(), {'contentRightsDeclaration': 'DOES_NOT_USE_THIRD_PARTY_CONTENT'}); print('text, categories and links saved')
def shots():
    loc = api('GET', f"/v1/appStoreVersions/{version()['id']}/appStoreVersionLocalizations")['data'][0]['id']; t = 'APP_DESKTOP'
    have = [s['id'] for s in api('GET', f'/v1/appStoreVersionLocalizations/{loc}/appScreenshotSets')['data'] if s['attributes']['screenshotDisplayType'] == t]
    s = have[0] if have else make('appScreenshotSets', {'screenshotDisplayType': t}, appStoreVersionLocalization=('appStoreVersionLocalizations', loc))['id']
    for old in api('GET', f'/v1/appScreenshotSets/{s}/appScreenshots')['data']: api('DELETE', f"/v1/appScreenshots/{old['id']}")
    for f in sorted(glob.glob(ROOT + '/store/screenshots/*.jpg')): upload('appScreenshots', f, appScreenshotSet=('appScreenshotSets', s))

def age():
    """Apple wants every answer in one request"""
    i = api('GET', f'/v1/apps/{app()}/appInfos')['data'][0]['id']; r = api('GET', f'/v1/appInfos/{i}/ageRatingDeclaration')['data']['id']
    a = {k: False for k in 'advertising gambling lootBox messagingAndChat parentalControls ageAssurance healthOrWellnessTopics unrestrictedWebAccess userGeneratedContent socialMedia sharedLocation datingAndRelationships'.split()}
    a.update({k: 'NONE' for k in 'alcoholTobaccoOrDrugUseOrReferences contests gamblingSimulated gunsOrOtherWeapons medicalOrTreatmentInformation profanityOrCrudeHumor sexualContentGraphicAndNudity sexualContentOrNudity horrorOrFearThemes matureOrSuggestiveThemes violenceCartoonOrFantasy violenceRealisticProlongedGraphicOrSadistic violenceRealistic'.split()})
    patch('ageRatingDeclarations', r, a); print('age answers saved')

def price():
    if api('GET', f'/v1/appPriceSchedules/{app()}/manualPrices', ok=(404,)).get('data'): return print('app price already set')
    pt = next(x['id'] for x in api('GET', f'/v1/apps/{app()}/appPricePoints?filter[territory]=USA&limit=200')['data'] if float(x['attributes']['customerPrice']) == 0)
    api('POST', '/v1/appPriceSchedules', {'data': {'type': 'appPriceSchedules', 'relationships': rel(app=('apps', app()), baseTerritory=('territories', 'USA'), manualPrices=[('appPrices', '${p}')])}, 'included': [{'type': 'appPrices', 'id': '${p}', 'attributes': {'startDate': None}, 'relationships': rel(appPricePoint=('appPricePoints', pt))}]}); print('app price: free')

def ready():
    """What a review needs: newest build, contact and notes, and countries (everywhere but mainland China, which wants extra filings)"""
    v = version(); b = api('GET', f'/v1/builds?filter[app]={app()}&filter[processingState]=VALID&sort=-uploadedDate&limit=1')['data']
    if b: patch('appStoreVersions', v['id'], None, build=('builds', b[0]['id'])); print('build', b[0]['attributes']['version'], 'attached')
    else: print('no processed build yet: upload one, then run this again')
    d = api('GET', f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail", ok=(404,)).get('data'); a = {'notes': A['notes'], 'demoAccountRequired': False}
    if not d or not d['attributes'].get('contactPhone'):  # same contact as the other iokig apps
        for o in api('GET', '/v1/apps?limit=50')['data']:
            vs = api('GET', f"/v1/apps/{o['id']}/appStoreVersions?limit=1")['data']; x = vs and api('GET', f"/v1/appStoreVersions/{vs[0]['id']}/appStoreReviewDetail", ok=(404,)).get('data')
            if x and x['attributes'].get('contactPhone'): a.update({k: x['attributes'][k] for k in ('contactFirstName', 'contactLastName', 'contactPhone')}); break
    a['contactEmail'] = 'contact.iokig@gmail.com'
    patch('appStoreReviewDetails', d['id'], a) if d else make('appStoreReviewDetails', a, appStoreVersion=('appStoreVersions', v['id'])); print('review contact and notes saved')
    if 'error' in api('GET', f'/v1/apps/{app()}/appAvailabilityV2', ok=(404,)):
        ts = [t['id'] for t in api('GET', '/v1/territories?limit=200')['data']]; ids = ['${t%d}' % i for i in range(len(ts))]
        api('POST', '/v2/appAvailabilities', {'data': {'type': 'appAvailabilities', 'attributes': {'availableInNewTerritories': True}, 'relationships': rel(app=('apps', app()), territoryAvailabilities=[('territoryAvailabilities', i) for i in ids])}, 'included': [{'type': 'territoryAvailabilities', 'id': i, 'attributes': {'available': t != 'CHN'}, 'relationships': rel(territory=('territories', t))} for i, t in zip(ids, ts)]}); print(len(ts) - 1, 'countries')
for job in sys.argv[1:] or ['text', 'age', 'price', 'shots']: globals()[job]()
