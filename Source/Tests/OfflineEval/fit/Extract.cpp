#define main evaluate_batch
#include "../Batch.cpp"
#undef main
#include <numeric>
int main(){
 int fd=open("TutorModel/model.safetensors",O_RDONLY);struct stat st;
 if(fd<0||fstat(fd,&st)||st.st_size!=1782040921)return 2;
 auto addr=(unsigned char*)mmap(nullptr,st.st_size,PROT_READ,MAP_PRIVATE,fd,0);
 if(addr==MAP_FAILED)return 3;
 string key;long offset;
 while(cin>>key && key!="END"){if(!(cin>>offset)||offset<0||offset>=st.st_size)return 4;dataMap[key]=addr+offset;}
 int count;
 while(cin>>count){
  nodes.clear();for(int i=0;i<28;i++){keys[i].clear();values[i].clear();}
  map<pair<int,int>,int> prefix;
  vector<pair<int,int>> targets;
  for(int i=0;i<count;i++){
   int n,total,prev=-1;if(!(cin>>n>>total)||n<1||total<=n||total>512)return 6;
   for(int j=0;j<total;j++){
    int t;if(!(cin>>t)||t<0||t>=151936)return 7;
    if(j>=n)targets.emplace_back(prev,t);
    if(j+1==total)break;
    auto [it,fresh]=prefix.emplace(make_pair(prev,t),nodes.size());
    if(fresh)nodes.push_back({t,prev,j});
    prev=it->second;
   }
  }
  if(nodes.size()>4000)return 8;
  V x=forward(0,nodes.size());
  for(int i=0;i<targets.size();i+=64){
   V input;
   int end=min((int)targets.size(),i+64);
   for(int j=i;j<end;j++){
    auto it=x.begin()+2048*targets[j].first;
    input.insert(input.end(),it,it+2048);
   }
   auto scores=linear("language_model.model.embed_tokens",input,2048,151936);
   vector<int> ids(151936);
   iota(ids.begin(),ids.end(),0);
   for(int j=i;j<end;j++){
    auto z=scores.data()+(j-i)*151936;
    nth_element(ids.begin(),ids.begin()+64,ids.end(),[&](int a,int b){return z[a]>z[b];});
    int label=targets[j].second;
    int cand[64]={label},k=1;
    for(int a=0;k<64;a++)if(ids[a]!=label)cand[k++]=ids[a];
    fwrite(cand,4,64,stdout);fwrite(input.data()+(j-i)*2048,4,2048,stdout);
   }
  }
  cerr<<targets.size()<<" supervised tokens\n";
 }
}
