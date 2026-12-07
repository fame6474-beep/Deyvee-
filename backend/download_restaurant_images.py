import os
import io
import time
import requests
from PIL import Image
from ddgs import DDGS

OUTPUT_DIR = r"d:\Hybrid Bar, Restraunt , Hotel rooms , Billing\deviyee_hotel_restaurant\frontend\assets\images"
WEB_OUTPUT_DIR = r"d:\Hybrid Bar, Restraunt , Hotel rooms , Billing\deviyee_hotel_restaurant\frontend\build\web\assets\assets\images"
os.makedirs(OUTPUT_DIR, exist_ok=True)
os.makedirs(WEB_OUTPUT_DIR, exist_ok=True)

RESTAURANT_ITEMS = [
    {"id": "29", "name": "Karimeen Pollichathu", "query": "Karimeen Pollichathu banana leaf Kerala"},
    {"id": "30", "name": "Kerala Fish Fry", "query": "Kerala Neymeen fish fry Kingfish slice"},
    {"id": "31", "name": "Kerala Beef Dry Fry", "query": "Kerala beef dry fry BDF coconut slices"},
    {"id": "32", "name": "Kerala Beef Roast", "query": "Kerala beef roast curry plate"},
    {"id": "33", "name": "Naadan Kozhi Curry", "query": "Kerala chicken curry Naadan kozhi curry"},
    {"id": "34", "name": "Malabar Mutton Pepper Roast", "query": "Mutton pepper fry Kerala roast"},
    {"id": "35", "name": "Malabar Chicken Dum Biryani", "query": "Malabar chicken dum biryani Kerala pot"},
    {"id": "36", "name": "Thalassery Mutton Biryani", "query": "Thalassery mutton biryani rice plate"},
    {"id": "37", "name": "Malabar Fish Biryani", "query": "Malabar fish biryani Kerala plate"},
    {"id": "38", "name": "Veg Dum Biryani", "query": "Veg dum biryani basmati pot"},
    {"id": "39", "name": "Malabar Kerala Porotta", "query": "Kerala parotta layered flaky flatbread"},
    {"id": "40", "name": "Coin Porotta", "query": "Kerala coin porotta small round"},
    {"id": "41", "name": "Soft Appam", "query": "Kerala appam hopper with stew"},
    {"id": "42", "name": "Butter Naan", "query": "Butter naan basket tandoor"},
    {"id": "43", "name": "Butter Chicken Masala", "query": "Butter chicken masala curry bowl cream"},
    {"id": "44", "name": "Paneer Butter Masala", "query": "Paneer butter masala curry bowl"},
    {"id": "45", "name": "Dal Tadka", "query": "Dal tadka yellow lentils tempered"},
    {"id": "46", "name": "Chicken 65", "query": "Chicken 65 fried curry leaves"},
    {"id": "47", "name": "Tandoori Chicken", "query": "Tandoori chicken roasted red mint chutney"},
    {"id": "48", "name": "Tender Coconut Shake", "query": "Tender coconut shake glass elaneer"},
    {"id": "49", "name": "Gulab Jamun", "query": "Gulab jamun ice cream bowl"},
    {"id": "50", "name": "Kerala Payasam", "query": "Kerala palada payasam kheer bowl"}
]

headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
}

def download_and_save(item):
    item_id = item["id"]
    dest_path = os.path.join(OUTPUT_DIR, f"{item_id}.jpg")
    web_dest_path = os.path.join(WEB_OUTPUT_DIR, f"{item_id}.jpg")
    
    print(f"Searching for [{item_id}] {item['name']}...")
    try:
        with DDGS() as ddgs:
            results = list(ddgs.images(item["query"], max_results=4))
    except Exception as e:
        print(f"  Search error: {e}")
        return False

    if not results:
        return False

    for r in results:
        candidates = [r.get("thumbnail"), r.get("image")]
        for url in candidates:
            if not url:
                continue
            try:
                resp = requests.get(url, headers=headers, timeout=6)
                if resp.status_code == 200 and len(resp.content) > 3000:
                    img = Image.open(io.BytesIO(resp.content)).convert('RGB')
                    img.thumbnail((600, 600), Image.Resampling.LANCZOS)
                    img.save(dest_path, "JPEG", quality=88)
                    img.save(web_dest_path, "JPEG", quality=88)
                    size_kb = os.path.getsize(dest_path) / 1024
                    print(f"  SUCCESS saved {item_id}.jpg ({size_kb:.1f} KB)")
                    return True
            except Exception:
                pass
    return False

def main():
    success = 0
    for item in RESTAURANT_ITEMS:
        if download_and_save(item):
            success += 1
        time.sleep(0.3)
    print(f"Done downloading restaurant images: {success}/{len(RESTAURANT_ITEMS)}")

if __name__ == "__main__":
    main()
