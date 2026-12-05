import numpy as np,time
a=np.ones(512*1024*1024//8);b=np.empty_like(a)
t=[];
for _ in range(5):
  s=time.time();np.copyto(b,a);t.append(time.time()-s)
print("GB/s",2*a.nbytes/min(t)/1e9)
